import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/data/local/app_database.dart';
import 'package:perennia/data/repositories/training_repositories.dart';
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

  group('TemplateDivergenceRepository', () {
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
    }) {
      return repositories.exercises.create(
        ExerciseDraft(
          name: name,
          type: ExerciseType(dimensions),
          defaultLoadUnit: TrainingUnit.kilogram,
        ),
      );
    }

    LoggedSet reps(String reps) {
      return LoggedSet.fromValues(<SetDimensionValue>[
        SetDimensionValue(
          dimension: DimensionId.reps,
          entered: reps,
          unit: TrainingUnit.repetition,
        ),
      ]);
    }

    LoggedSet weightReps(String load, String reps) {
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

    Future<String> addFixed(
      String entryId,
      LoggedSet targets, {
      required int repeat,
      Duration? restAfter,
    }) {
      return repositories.workoutTemplates.addPrescription(
        entryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: targets,
          repeat: repeat,
          restAfter: restAfter,
        ),
      );
    }

    Future<({String templateId, String benchId, String rowId})>
        createMixedTemplate({String name = 'Push A', String? notes}) async {
      final benchId = await createExercise(name: 'Bench Press');
      final rowId = await createExercise(name: 'Barbell Row');
      final templateId = await repositories.workoutTemplates.create(
        WorkoutTemplateDraft(name: name, notes: notes),
      );
      final benchEntryId =
          await repositories.workoutTemplates.addExercise(templateId, benchId);
      await addFixed(
        benchEntryId,
        reps('5'),
        repeat: 2,
        restAfter: const Duration(seconds: 90),
      );
      final rowEntryId =
          await repositories.workoutTemplates.addExercise(templateId, rowId);
      await repositories.workoutTemplates.addPrescription(
        rowEntryId,
        PrescriptionDraft(
          mode: PrescriptionMode.copyPrevious,
          values: LoggedSet.completion(),
          repeat: 3,
          restAfter: const Duration(seconds: 45),
        ),
      );
      return (templateId: templateId, benchId: benchId, rowId: rowId);
    }

    /// Push A for CUJ 10 and 11: Bench Press (a note, 5 reps then 2 x 3
    /// reps), Triceps Pushdown 3 x 12 and Lateral Raise 3 x 15 in a
    /// superset of 3 rounds, then Overhead Press 3 x 8.
    Future<_PushA> createPushA() async {
      final benchId = await createExercise(name: 'Bench Press');
      final tricepsId = await createExercise(name: 'Triceps Pushdown');
      final lateralId = await createExercise(name: 'Lateral Raise');
      final pressId = await createExercise(name: 'Overhead Press');
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Push A'),
      );
      final benchEntryId = await repositories.workoutTemplates.addExercise(
        templateId,
        benchId,
        note: 'Pause on the chest',
      );
      await addFixed(benchEntryId, reps('5'), repeat: 1);
      await addFixed(
        benchEntryId,
        reps('3'),
        repeat: 2,
        restAfter: const Duration(seconds: 180),
      );
      final tricepsEntryId = await repositories.workoutTemplates
          .addExercise(templateId, tricepsId);
      await addFixed(tricepsEntryId, reps('12'), repeat: 3);
      final lateralEntryId = await repositories.workoutTemplates
          .addExercise(templateId, lateralId);
      await addFixed(lateralEntryId, reps('15'), repeat: 3);
      final pressEntryId =
          await repositories.workoutTemplates.addExercise(templateId, pressId);
      await addFixed(pressEntryId, reps('8'), repeat: 3);
      await repositories.workoutTemplates.createTemplateGroup(
        templateId,
        TemplateGroupDraft(
          name: 'Arms',
          colorHex: '#4A8FE0',
          rounds: 3,
          orderedTemplateExerciseIds: <String>[tricepsEntryId, lateralEntryId],
        ),
      );
      final workoutId = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      ))
          .workoutId;
      return _PushA(
        templateId: templateId,
        workoutId: workoutId,
        benchId: benchId,
        tricepsId: tricepsId,
        lateralId: lateralId,
        pressId: pressId,
      );
    }

    Future<List<LoggedSetRecord>> setsOf(
      String workoutId,
      String exerciseId,
    ) async {
      return (await repositories.sets.listActiveForWorkout(workoutId))
          .where((set) => set.exerciseId == exerciseId)
          .toList(growable: false);
    }

    Future<void> logSet(
      String workoutId,
      String exerciseId,
      LoggedSet values, {
      bool isCompleted = true,
    }) async {
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: workoutId,
          exerciseId: exerciseId,
          position: await repositories.sets.nextPositionForWorkout(workoutId),
          values: values,
          isCompleted: isCompleted,
        ),
      );
    }

    /// CUJ 10: Dips added with two sets of 10 (a load pyramid), a fourth
    /// Bench Press set, one Triceps Pushdown Planned Set swiped away.
    Future<String> applyCuj10(_PushA push) async {
      final dipsId = await createExercise(name: 'Dips');
      await logSet(push.workoutId, push.benchId, reps('3'));
      final triceps = await setsOf(push.workoutId, push.tricepsId);
      await repositories.sets.softDelete(triceps.first.id);
      await repositories.workoutExercises.create(
        WorkoutExerciseDraft(workoutId: push.workoutId, exerciseId: dipsId),
      );
      await logSet(push.workoutId, dipsId, weightReps('20', '10'));
      await logSet(push.workoutId, dipsId, weightReps('25', '10'));
      return dipsId;
    }

    Future<WorkoutTemplateRecord> template(String id) async {
      return (await repositories.workoutTemplates.getById(id))!;
    }

    test(
        'a Template materialized and performed unchanged is zero divergence '
        'by construction, including copy-previous', () async {
      final built = await createMixedTemplate();
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );

      final summary = await repositories.templateDivergence.summaryForWorkout(
        result.workoutId,
      );

      expect(summary, isNotNull);
      expect(summary!.workoutTemplateId, built.templateId);
      expect(summary.hasDivergence, isFalse);
      expect(summary.divergence.addedExercises, isEmpty);
      expect(summary.divergence.removedExercises, isEmpty);
      expect(summary.divergence.changedExercises, isEmpty);
      expect(summary.divergence.groupsChanged, isFalse);
    });

    test('logging an extra exercise mid-workout diverges as added', () async {
      final built = await createMixedTemplate();
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );

      final dipsId = await createExercise(
        name: 'Dips',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      await repositories.workoutExercises.create(
        WorkoutExerciseDraft(workoutId: result.workoutId, exerciseId: dipsId),
      );
      await logSet(result.workoutId, dipsId, reps('12'));

      final summary = await repositories.templateDivergence.summaryForWorkout(
        result.workoutId,
      );

      expect(summary!.hasDivergence, isTrue);
      expect(summary.divergence.addedExercises, hasLength(1));
      expect(summary.divergence.addedExercises.single.exerciseName, 'Dips');
      expect(summary.divergence.removedExercises, isEmpty);
      expect(summary.divergence.changedExercises, isEmpty);
    });

    test(
        'a Workout holding one exercise twice has no divergence and no '
        'Update', () async {
      final built = await createMixedTemplate();
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      // The app's own create returns the existing row, so the second one
      // arrives as a synced row would.
      await database.into(database.workoutExercises).insert(
            WorkoutExercisesCompanion.insert(
              id: 'second-bench',
              workoutId: result.workoutId,
              exerciseId: built.benchId,
              position: 99,
              updatedAt: DateTime.utc(2026, 7, 12, 8, 30),
            ),
          );
      final before = _shape(await template(built.templateId));

      expect(
        await repositories.templateDivergence.summaryForWorkout(
          result.workoutId,
        ),
        isNull,
      );
      expect(
        await repositories.templateDivergence.updateTemplateFromWorkout(
          result.workoutId,
        ),
        isNull,
      );
      expect(_shape(await template(built.templateId)), before);
    });

    test('editing a fixed Set\'s performed value is not divergence', () async {
      final built = await createMixedTemplate();
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );

      final sets = await setsOf(result.workoutId, built.benchId);
      await repositories.sets.updateValues(
        sets.first.id,
        values: weightReps('105', '4'),
      );

      final summary = await repositories.templateDivergence.summaryForWorkout(
        result.workoutId,
      );

      expect(summary!.hasDivergence, isFalse);
    });

    test(
        'CUJ 11: heavier loads, missed reps, an unlogged Planned Set, a Not '
        'done set and a reorder give no divergence', () async {
      final push = await createPushA();

      for (final set in await setsOf(push.workoutId, push.benchId)) {
        await repositories.sets.updateValues(
          set.id,
          values: weightReps('110', '3'),
        );
        await repositories.sets.setCompleted(set.id, isCompleted: true);
      }
      final triceps = await setsOf(push.workoutId, push.tricepsId);
      await repositories.sets.updateValues(
        triceps[0].id,
        values: weightReps('30', '9'),
      );
      await repositories.sets.setCompleted(triceps[0].id, isCompleted: true);
      // Not done: logged, then put back to planned.
      await repositories.sets.setCompleted(triceps[1].id, isCompleted: true);
      await repositories.sets.setCompleted(triceps[1].id, isCompleted: false);
      // triceps[2] and every other set stay unlogged.
      final workoutExercises = await repositories.workoutExercises
          .listActiveForWorkout(push.workoutId);
      await repositories.workoutExercises.reorderForWorkout(
        workoutId: push.workoutId,
        orderedIds: workoutExercises.reversed
            .map((exercise) => exercise.id)
            .toList(growable: false),
      );

      final summary = await repositories.templateDivergence.summaryForWorkout(
        push.workoutId,
      );

      expect(summary!.hasDivergence, isFalse);
    });

    test(
        'CUJ 10: Update appends Dips with reps targets and no load, grows '
        'Bench Press on its last Prescription, takes one Triceps set off the '
        'end, and keeps every other target, note, id and group round',
        () async {
      final push = await createPushA();
      final before = await template(push.templateId);
      final dipsId = await applyCuj10(push);

      final summary = await repositories.templateDivergence.summaryForWorkout(
        push.workoutId,
      );
      expect(summary!.hasDivergence, isTrue);
      expect(
        summary.divergence.addedExercises.map((e) => e.exerciseName),
        ['Dips'],
      );
      expect(summary.divergence.removedExercises, isEmpty);
      expect(
        summary.divergence.changedExercises.map((e) => e.exerciseName),
        ['Bench Press', 'Triceps Pushdown'],
      );
      expect(summary.divergence.groupsChanged, isFalse);

      final result = await repositories.templateDivergence
          .updateTemplateFromWorkout(push.workoutId, batchId: 'update-1');
      expect(result!.workoutTemplateId, push.templateId);
      expect(result.activityBatchId, 'update-1');

      final after = await template(push.templateId);
      expect(
        after.exercises.map((entry) => entry.exerciseId),
        [push.benchId, push.tricepsId, push.lateralId, push.pressId, dipsId],
      );
      for (var index = 0; index < before.exercises.length; index += 1) {
        expect(after.exercises[index].id, before.exercises[index].id);
        expect(after.exercises[index].note, before.exercises[index].note);
      }
      expect(after.exercises.first.note, 'Pause on the chest');

      final bench = after.exercises[0].prescriptions;
      final benchBefore = before.exercises[0].prescriptions;
      expect(bench.map((p) => p.id), benchBefore.map((p) => p.id));
      expect(bench.map((p) => p.repeat), [1, 3]);
      expect(bench.map((p) => p.values), benchBefore.map((p) => p.values));
      expect(bench.last.restAfter, const Duration(seconds: 180));

      final triceps = after.exercises[1].prescriptions.single;
      expect(triceps.id, before.exercises[1].prescriptions.single.id);
      expect(triceps.repeat, 2);
      expect(triceps.values, reps('12'));

      for (final index in [2, 3]) {
        final prescription = after.exercises[index].prescriptions.single;
        final previous = before.exercises[index].prescriptions.single;
        expect(prescription.id, previous.id);
        expect(prescription.repeat, previous.repeat);
        expect(prescription.values, previous.values);
      }

      final dips = after.exercises.last.prescriptions.single;
      expect(dips.mode, PrescriptionMode.fixed);
      expect(dips.values, reps('10'));
      expect(dips.values.load, isNull);
      expect(dips.repeat, 2);

      expect(after.groups.single.id, before.groups.single.id);
      expect(after.groups.single.rounds, 3);
      expect(
        after.groups.single.members.map((m) => m.templateExerciseId),
        before.groups.single.members.map((m) => m.templateExerciseId),
      );

      final afterSummary = await repositories.templateDivergence
          .summaryForWorkout(push.workoutId);
      expect(afterSummary!.hasDivergence, isFalse);
    });

    test('one Undo of the merge batch restores the Template exactly', () async {
      final push = await createPushA();
      final before = _shape(await template(push.templateId));
      await applyCuj10(push);

      final result = await repositories.templateDivergence
          .updateTemplateFromWorkout(push.workoutId);
      expect(_shape(await template(push.templateId)), isNot(before));

      final undo =
          await repositories.activityLog.undoBatch(result!.activityBatchId);

      expect(undo.conflicts, isEmpty);
      expect(_shape(await template(push.templateId)), before);
    });

    test(
        'an entry removed from a group is freed first, the group rewritten '
        'with its other members, and one Undo restores it', () async {
      final push = await createPushA();
      final faceId = await createExercise(name: 'Face Pull');
      final initial = await template(push.templateId);
      final faceEntryId = await repositories.workoutTemplates
          .addExercise(push.templateId, faceId);
      await addFixed(faceEntryId, reps('15'), repeat: 2);
      await repositories.workoutTemplates.updateTemplateGroup(
        initial.groups.single.id,
        TemplateGroupDraft(
          name: 'Arms',
          colorHex: '#4A8FE0',
          rounds: 3,
          orderedTemplateExerciseIds: <String>[
            initial.exercises[1].id,
            initial.exercises[2].id,
            faceEntryId,
          ],
        ),
      );
      final materialized = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: push.templateId),
        now: DateTime(2026, 7, 13, 8),
      );
      final workoutExercises = await repositories.workoutExercises
          .listActiveForWorkout(materialized.workoutId);
      await repositories.workoutExercises.softDelete(
        workoutExercises
            .firstWhere((exercise) => exercise.exerciseId == push.tricepsId)
            .id,
      );
      final before = await template(push.templateId);

      final summary = await repositories.templateDivergence.summaryForWorkout(
        materialized.workoutId,
      );
      expect(
        summary!.divergence.removedExercises.map((e) => e.exerciseName),
        ['Triceps Pushdown'],
      );
      expect(summary.divergence.groupsChanged, isTrue);

      final result = await repositories.templateDivergence
          .updateTemplateFromWorkout(materialized.workoutId);

      final after = await template(push.templateId);
      expect(
        after.exercises.map((entry) => entry.exerciseId),
        isNot(contains(push.tricepsId)),
      );
      final group = after.groups.single;
      expect(group.id, before.groups.single.id);
      expect(group.rounds, 1);
      expect(
        group.members.map((member) => member.templateExerciseId),
        [before.exercises[2].id, faceEntryId],
      );

      final undo =
          await repositories.activityLog.undoBatch(result!.activityBatchId);
      expect(undo.conflicts, isEmpty);
      expect(_shape(await template(push.templateId)), _shape(before));
    });

    test(
        'two groups left with one member each dissolve, and one Undo brings '
        'both back', () async {
      final push = await createPushA();
      final initial = await template(push.templateId);
      final faceId = await createExercise(name: 'Face Pull');
      final faceEntryId = await repositories.workoutTemplates
          .addExercise(push.templateId, faceId);
      await addFixed(faceEntryId, reps('15'), repeat: 2);
      await repositories.workoutTemplates.createTemplateGroup(
        push.templateId,
        TemplateGroupDraft(
          name: 'Shoulders',
          colorHex: '#E0A24A',
          rounds: 2,
          orderedTemplateExerciseIds: <String>[
            initial.exercises[3].id,
            faceEntryId,
          ],
        ),
      );
      final materialized = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: push.templateId),
        now: DateTime(2026, 7, 13, 8),
      );
      final workoutExercises = await repositories.workoutExercises
          .listActiveForWorkout(materialized.workoutId);
      for (final exerciseId in [push.tricepsId, faceId]) {
        await repositories.workoutExercises.softDelete(
          workoutExercises
              .firstWhere((exercise) => exercise.exerciseId == exerciseId)
              .id,
        );
      }
      final before = await template(push.templateId);
      expect(before.groups, hasLength(2));

      final result = await repositories.templateDivergence
          .updateTemplateFromWorkout(materialized.workoutId);

      final after = await template(push.templateId);
      expect(after.groups, isEmpty);
      expect(
        after.exercises.map((entry) => entry.exerciseId),
        [push.benchId, push.lateralId, push.pressId],
      );

      final undo =
          await repositories.activityLog.undoBatch(result!.activityBatchId);
      expect(undo.conflicts, isEmpty);
      expect(_shape(await template(push.templateId)), _shape(before));
    });

    test('a Prescription written by the merge has null load columns', () async {
      final push = await createPushA();
      await applyCuj10(push);

      await repositories.templateDivergence
          .updateTemplateFromWorkout(push.workoutId);

      final rows = await database.select(database.prescriptions).get();
      final active = rows.where((row) => row.deletedAt == null).toList();
      expect(active, isNotEmpty);
      for (final row in active) {
        expect(row.loadValue, isNull);
        expect(row.loadUnit, isNull);
        expect(row.loadEntered, isNull);
      }
    });

    test('CUJ 13: a stored Template load does not create divergence', () async {
      final push = await createPushA();
      final stored = await template(push.templateId);
      final benchPrescriptionId = stored.exercises.first.prescriptions.last.id;
      await database.customStatement(
        "UPDATE prescriptions SET load_value = 100, load_unit = 'kilogram', "
        "load_entered = '100' WHERE id = ?",
        [benchPrescriptionId],
      );
      final withLoad = await template(push.templateId);
      expect(
          withLoad.exercises.first.prescriptions.last.values.load, isNotNull);

      final workoutId = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: push.templateId),
        now: DateTime(2026, 7, 13, 8),
      ))
          .workoutId;
      final summary = await repositories.templateDivergence.summaryForWorkout(
        workoutId,
      );

      expect(summary!.hasDivergence, isFalse);
    });

    test(
        'a Workout with no Template Link has no divergence summary, and '
        'Update is a silent no-op', () async {
      final workoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime(2026, 7, 12, 8),
          timezone: 'UTC',
        ),
      );

      expect(
        await repositories.templateDivergence.summaryForWorkout(workoutId),
        isNull,
      );
      expect(
        await repositories.templateDivergence
            .updateTemplateFromWorkout(workoutId),
        isNull,
      );
    });

    test(
        'Update keeps the Template\'s id, name, notes, Routine membership, '
        'the Template Link and copy-previous modes', () async {
      final built = await createMixedTemplate(
        name: 'Push A',
        notes: 'Barbell day',
      );
      final routineId = await repositories.routinePlans.create(
        const RoutinePlanDraft(name: 'Hybrid week'),
      );
      await repositories.routinePlans.addTemplateReference(
        routineId,
        built.templateId,
      );
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      await logSet(result.workoutId, built.rowId, weightReps('60', '8'));

      final updateResult = await repositories.templateDivergence
          .updateTemplateFromWorkout(result.workoutId);

      expect(updateResult!.workoutTemplateId, built.templateId);
      final after = await template(built.templateId);
      expect(after.name, 'Push A');
      expect(after.notes, 'Barbell day');
      final row = after.exercises
          .firstWhere((exercise) => exercise.exerciseId == built.rowId)
          .prescriptions
          .single;
      expect(row.mode, PrescriptionMode.copyPrevious);
      expect(row.repeat, 4);
      expect(row.restAfter, const Duration(seconds: 45));

      final routine = await repositories.routinePlans.getById(routineId);
      expect(
        routine!.entries.map((entry) => entry.workoutTemplateId),
        contains(built.templateId),
      );
      final link = await repositories.templateMaterialize.getByWorkoutId(
        result.workoutId,
      );
      expect(link!.workoutTemplateId, built.templateId);
    });

    test(
        'appending an exercise whose entry was removed earlier archives the '
        'revived entry\'s old Prescriptions, so it plans only the Workout\'s '
        'sets', () async {
      final benchId = await createExercise(
        name: 'Bench Press',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final curlId = await createExercise(
        name: 'Curl',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Upper'),
      );
      final benchEntryId =
          await repositories.workoutTemplates.addExercise(templateId, benchId);
      await addFixed(benchEntryId, reps('5'), repeat: 3);
      final curlEntryId =
          await repositories.workoutTemplates.addExercise(templateId, curlId);
      await addFixed(curlEntryId, reps('10'), repeat: 3);

      // Week 1: Curls skipped; Update removes the Curl entry.
      final week1 = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 5, 8),
      ))
          .workoutId;
      final curlExercise =
          (await repositories.workoutExercises.listActiveForWorkout(week1))
              .firstWhere((exercise) => exercise.exerciseId == curlId);
      for (final set in await setsOf(week1, curlId)) {
        await repositories.sets.softDelete(set.id);
      }
      await repositories.workoutExercises.softDelete(curlExercise.id);
      final week1Summary =
          await repositories.templateDivergence.summaryForWorkout(week1);
      expect(
        week1Summary!.divergence.removedExercises.single.exerciseName,
        'Curl',
      );
      await repositories.templateDivergence.updateTemplateFromWorkout(week1);
      expect(
        (await template(templateId))
            .exercises
            .map((exercise) => exercise.exerciseId),
        <String>[benchId],
      );

      // Week 2: three sets of Curls, then Update again.
      final week2 = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      ))
          .workoutId;
      await repositories.workoutExercises.create(
        WorkoutExerciseDraft(workoutId: week2, exerciseId: curlId),
      );
      for (var i = 0; i < 3; i += 1) {
        await logSet(week2, curlId, reps('10'));
      }
      await repositories.templateDivergence.updateTemplateFromWorkout(week2);

      final curl = (await template(templateId))
          .exercises
          .firstWhere((exercise) => exercise.exerciseId == curlId);
      expect(curl.prescriptions, hasLength(1));
      expect(curl.prescriptions.single.repeat, 3);
      final again =
          await repositories.templateDivergence.summaryForWorkout(week2);
      expect(again!.hasDivergence, isFalse);
    });

    test(
        'Update merges a Workout logged before its exercise\'s Exercise Type '
        'changed: Prescriptions validate against their own dimensions',
        () async {
      final plankId = await createExercise(
        name: 'Plank',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final hangId = await createExercise(
        name: 'Dead Hang',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Core'),
      );
      final plankEntryId =
          await repositories.workoutTemplates.addExercise(templateId, plankId);
      await addFixed(plankEntryId, reps('30'), repeat: 2);
      final workoutId = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      ))
          .workoutId;
      await logSet(workoutId, plankId, reps('30'));
      await repositories.workoutExercises.create(
        WorkoutExerciseDraft(workoutId: workoutId, exerciseId: hangId),
      );
      await logSet(workoutId, hangId, reps('20'));
      for (final (id, name) in <(String, String)>[
        (plankId, 'Plank'),
        (hangId, 'Dead Hang'),
      ]) {
        await repositories.exercises.update(
          id,
          ExerciseDraft(
            name: name,
            type: ExerciseType(const <DimensionId>[DimensionId.duration]),
            defaultLoadUnit: TrainingUnit.kilogram,
          ),
        );
      }

      final result = await repositories.templateDivergence
          .updateTemplateFromWorkout(workoutId);

      expect(result, isNotNull);
      final after = await template(templateId);
      final plank = after.exercises
          .firstWhere((exercise) => exercise.exerciseId == plankId);
      expect(plank.prescriptions.single.repeat, 3);
      expect(plank.prescriptions.single.values, reps('30'));
      final hang = after.exercises
          .firstWhere((exercise) => exercise.exerciseId == hangId);
      expect(hang.prescriptions.single.values, reps('20'));
      expect(hang.prescriptions.single.repeat, 1);
    });

    test(
        'the overflow verb can Update a linked Workout at any later time, '
        'even with zero divergence, and writes nothing', () async {
      final built = await createMixedTemplate();
      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: built.templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      final before = _shape(await template(built.templateId));

      final updateResult = await repositories.templateDivergence
          .updateTemplateFromWorkout(result.workoutId);

      expect(updateResult, isNotNull);
      expect(_shape(await template(built.templateId)), before);
    });

    test(
        'reading the divergence summary never writes anything — dismissing '
        'is a silent no with no state recorded', () async {
      final push = await createPushA();
      await applyCuj10(push);
      final before = await template(push.templateId);

      final summary = await repositories.templateDivergence.summaryForWorkout(
        push.workoutId,
      );
      expect(summary!.hasDivergence, isTrue);

      final after = await template(push.templateId);
      expect(after.updatedAt, before.updatedAt);
      expect(_shape(after), _shape(before));
    });
  });
}

final class _PushA {
  const _PushA({
    required this.templateId,
    required this.workoutId,
    required this.benchId,
    required this.tricepsId,
    required this.lateralId,
    required this.pressId,
  });

  final String templateId;
  final String workoutId;
  final String benchId;
  final String tricepsId;
  final String lateralId;
  final String pressId;
}

/// Everything about a Template that the merge could change, ids included,
/// in a form `equals` compares deeply.
List<Object?> _shape(WorkoutTemplateRecord record) {
  return <Object?>[
    record.name,
    record.notes,
    [
      for (final entry in record.exercises)
        [
          entry.id,
          entry.exerciseId,
          entry.position,
          entry.note,
          [
            for (final prescription in entry.prescriptions)
              [
                prescription.id,
                prescription.position,
                prescription.mode,
                prescription.values.values.values
                    .map((value) => '${value.dimension}:${value.entered}')
                    .join(','),
                prescription.repeat,
                prescription.restAfter,
              ],
          ],
        ],
    ],
    [
      for (final group in record.groups)
        [
          group.id,
          group.name,
          group.colorHex,
          group.rounds,
          group.position,
          [for (final member in group.members) member.templateExerciseId],
        ],
    ],
  ];
}
