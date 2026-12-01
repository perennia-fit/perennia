import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, driftRuntimeOptions;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/data/local/app_database.dart';
import 'package:perennia/data/repositories/training_repositories.dart';
import 'package:perennia/domain/training/training_dimensions.dart';
import 'package:perennia/features/analytics/repositories/exercise_analytics_repository.dart';
import 'package:perennia/features/catalog/repositories/exercise_catalog_repository.dart';
import 'package:perennia/features/catalog/widgets/exercise_catalog_picker.dart';
import 'package:perennia/features/home/widgets/finish_summary_sheet.dart';
import 'package:perennia/features/home/widgets/workout_screen.dart'
    show workoutScreenRouteName;
import 'package:perennia/features/progress/repositories/progress_feature_repository.dart';
import 'package:perennia/features/settings/repositories/settings_repository.dart';
import 'package:perennia/features/analytics/widgets/exercise_overview_screen.dart';
import 'package:perennia/features/training/services/rest_cues.dart';
import 'package:perennia/features/training/services/timer_background_scheduler.dart';
import 'package:perennia/features/training/services/timer_cue_player.dart';
import 'package:perennia/features/training/services/timer_notification_router.dart'
    show buildExercisePageRoute;
import 'package:perennia/features/training/widgets/rest_strip.dart';
import 'package:perennia/features/training/widgets/training_screen.dart';
import 'package:perennia/l10n/l10n.dart';
import 'package:perennia/theme/theme.dart';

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

  setUp(RestStrip.resetBackgroundAlertsNoticeForTesting);
  setUp(RestStrip.resetCuesPreparedForTesting);

  group('training screen', () {
    late AppDatabase database;
    late TrainingRepositories repositories;

    setUp(() {
      database = AppDatabase.inMemory();
      repositories = TrainingRepositories(database);
    });

    tearDown(() async {
      await database.close();
    });

    _testTrainingScreen(
        'renders exactly the fields for a load and reps exercise', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Back Squat',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        findsOneWidget,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        findsOneWidget,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.duration)),
        findsNothing,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.distance)),
        findsNothing,
      );
      expect(
        find.byKey(TrainingScreen.decrementButtonKey(DimensionId.load)),
        findsOneWidget,
      );
      expect(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.load)),
        findsOneWidget,
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        isEmpty,
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        isEmpty,
      );
      expect(find.byKey(TrainingScreen.commentFieldKey), findsOneWidget);
      expect(find.byKey(TrainingScreen.sideFieldKey), findsNothing);
      expect(find.byKey(TrainingScreen.rpeFieldKey), findsNothing);
    });

    _testTrainingScreen(
        'tapping a dimension field selects its value to replace it', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Back Squat',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);
      final loadField =
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load));
      await tester.enterText(loadField, '0');
      await tester.pump();

      await tester.tap(loadField);
      await tester.pump();

      final controller = tester.widget<TextField>(loadField).controller!;
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
    });

    _testTrainingScreen('uses the settings default increment for load steppers',
        (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Back Squat',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        settingsRepository: InMemorySettingsRepository(
          const AppSettings(defaultWeightIncrement: 5),
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));

      await tester.tap(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.load)),
      );
      await tester.pump();
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '5',
      );

      await tester.tap(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.reps)),
      );
      await tester.pump();
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '1',
      );
    });

    _testTrainingScreen('renders exactly the fields for a timed exercise', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Plank',
          type: ExerciseType(const <DimensionId>[DimensionId.duration]),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        findsNothing,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        findsNothing,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.duration)),
        findsOneWidget,
      );
      expect(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.distance)),
        findsNothing,
      );
    });

    _testTrainingScreen(
        'increments and decrements dimension inputs by defaults', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '80',
      );
      await tester.tap(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.load)),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.reps)),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(TrainingScreen.decrementButtonKey(DimensionId.reps)),
      );
      await tester.pump();

      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '82.5',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
    });

    _testTrainingScreen('saves a self-describing set for the workout exercise',
        (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      );
      final sets = await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(
          workoutExercise!.workoutId,
        ),
      );
      final logs = await tester.runAsync(
        repositories.activityLog.listEntries,
      );

      expect(sets, hasLength(1));
      final savedSet = sets!.single;
      expect(savedSet.exerciseId, workoutExercise!.exerciseId);
      expect(savedSet.values.dimensionIds, <DimensionId>[
        DimensionId.load,
        DimensionId.reps,
      ]);
      expect(savedSet.values.load?.entered, '100');
      expect(savedSet.values.reps?.entered, '5');
      expect(savedSet.isCompleted, isTrue);
      expect(
        logs!
            .where(
              (entry) =>
                  entry.entityTable == AppDatabase.loggedSetsTable &&
                  entry.entityId == savedSet.id &&
                  entry.beforeImage == null &&
                  entry.afterImage?['load_entered'] == '100' &&
                  entry.afterImage?['reps_entered'] == '5',
            )
            .length,
        1,
      );
      expect(savedSet.comment, isNull);
      expect(savedSet.side, isNull);
      expect(savedSet.rpe, isNull);
    });

    _testTrainingScreen(
      'saves a sparse cardio set with duration parts and no distance',
      (tester) async {
        final workoutExerciseId = await tester.runAsync(
          () => _createWorkoutExercise(
            repositories,
            name: 'Stair Master',
            type: ExerciseType(
              const <DimensionId>[
                DimensionId.distance,
                DimensionId.duration,
              ],
            ),
          ),
        );
        final workoutExercise = await tester.runAsync(
          () => repositories.workoutExercises.getById(workoutExerciseId!),
        );
        final setStream = StreamController<List<LoggedSetRecord>>();
        addTearDown(setStream.close);

        await _emitSets(
            tester, repositories, workoutExercise!.workoutId, setStream);
        await _pumpTrainingScreen(
          tester,
          repositories,
          workoutExerciseId!,
          setsStream: setStream.stream,
        );

        expect(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.distance)),
          findsOneWidget,
        );
        expect(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.duration)),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(TrainingScreen.durationHoursFieldKey),
          '1',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.durationMinutesFieldKey),
          '2',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.durationSecondsFieldKey),
          '3',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(
          tester,
          repositories,
          workoutExercise.workoutId,
          setStream,
        );

        final sets = await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(
            workoutExercise.workoutId,
          ),
        );

        expect(sets, hasLength(1));
        final savedSet = sets!.single;
        expect(savedSet.values.dimensionIds, <DimensionId>[
          DimensionId.duration,
        ]);
        expect(savedSet.values.duration?.entered, '3723');
        expect(savedSet.values.distance, isNull);
        expect(find.text('1:02:03'), findsOneWidget);
      },
    );

    _testTrainingScreen('keeps saved dimensions as defaults for the next set', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      );
      final sets = await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(
          workoutExercise!.workoutId,
        ),
      );

      expect(sets, hasLength(2));
      expect(sets!.map((set) => set.position), <int>[0, 1]);
      expect(
        sets.map((set) => set.values.load?.entered),
        <String?>['100', '100'],
      );
      expect(
        sets.map((set) => set.values.reps?.entered),
        <String?>['5', '5'],
      );
    });

    _testTrainingScreen(
        'Log set starts the rest in the strip; Stop, then Start rest', (
      tester,
    ) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        timerBackgroundScheduler: scheduler,
      );

      // Idle: Start rest, and the strip sits directly above Log set.
      expect(find.byKey(TrainingScreen.restStripStartKey), findsOneWidget);
      _expectMinimumTargetSize(
        tester,
        find.byKey(TrainingScreen.restStripStartKey),
      );
      expect(
        tester.getRect(find.byKey(TrainingScreen.restStripKey)).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(TrainingScreen.logSetButtonKey)).top,
        ),
      );

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      RestTimerRecord? timer = await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise.workoutId,
        ),
      );
      expect(timer?.duration, const Duration(seconds: 120));
      expect(timer?.sourceSetId, isNotNull);

      // Stop is hidden while Log set's message shows, and ignores taps for a
      // moment after it ends.
      await tester.pump(_confirmationDuration);
      await tester.pump(_undoEndedGrace);
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));
      expect(_restStripSeconds(tester), inInclusiveRange(117, 120));
      expect(find.byKey(TrainingScreen.restStripStartKey), findsNothing);

      await tester.tap(find.byKey(TrainingScreen.restStripStopKey));
      await _settleRepositoryWork(tester);

      timer = await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise.workoutId,
        ),
      );
      expect(timer, isNull);
      expect(scheduler.cancels, isNotEmpty);
      await _waitForFinder(
        tester,
        find.byKey(TrainingScreen.restStripStartKey),
      );

      // Start rest starts the form's Rest after: 2:00 stepped down to 1:30.
      await tester.tap(find.byKey(TrainingScreen.restAfterDecrementKey));
      await tester.tap(find.byKey(TrainingScreen.restAfterDecrementKey));
      await tester.pump();
      expect(_restText(tester), '1:30');
      await tester.tap(find.byKey(TrainingScreen.restStripStartKey));
      await _settleRepositoryWork(tester);

      timer = await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise.workoutId,
        ),
      );
      expect(timer?.duration, const Duration(seconds: 90));
      expect(timer?.sourceSetId, isNull);
      expect(scheduler.schedules.last.timerId, timer!.id);
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));
    });

    _testTrainingScreen('Start rest is disabled at Off', (tester) async {
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId);
      // 2:00 down to Off in 15 s steps.
      for (var step = 0; step < 8; step += 1) {
        await tester.tap(find.byKey(TrainingScreen.restAfterDecrementKey));
      }
      await tester.pump();

      expect(_restText(tester), 'Off');
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(TrainingScreen.restStripStartKey),
            )
            .onPressed,
        isNull,
      );
    });

    _testTrainingScreen(
        'the strip adjusts a running rest and reschedules its alert', (
      tester,
    ) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      ))!;
      final timerId = (await tester.runAsync<String>(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: workoutExercise.workoutId,
            duration: const Duration(seconds: 90),
          ),
        ),
      ))!;
      final before = (await tester.runAsync(
        () => repositories.restTimers.getById(timerId),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId,
        timerBackgroundScheduler: scheduler,
      );
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));
      expect(_restStripSeconds(tester), inInclusiveRange(87, 90));

      await tester.tap(find.byKey(TrainingScreen.restStripAdjustKey(15)));
      await _settle(tester);

      var timer = (await tester.runAsync(
        () => repositories.restTimers.getById(timerId),
      ))!;
      expect(timer.duration, const Duration(seconds: 105));
      expect(
        timer.deadlineAt.difference(before.deadlineAt),
        const Duration(seconds: 15),
      );
      expect(scheduler.cancels, <String>[timerId]);
      expect(scheduler.schedules.single.deadlineAt, timer.deadlineAt.toUtc());
      expect(_restStripSeconds(tester), inInclusiveRange(102, 105));

      await tester.tap(find.byKey(TrainingScreen.restStripAdjustKey(-15)));
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.restStripAdjustKey(-15)));
      await _settle(tester);

      timer = (await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getById(timerId),
      ))!;
      expect(timer.duration, const Duration(seconds: 75));
      expect(scheduler.cancels, <String>[timerId, timerId, timerId]);
      expect(scheduler.schedules.last.deadlineAt, timer.deadlineAt.toUtc());
      expect(_restStripSeconds(tester), inInclusiveRange(72, 75));

      await tester.tap(find.byKey(TrainingScreen.restStripStopKey));
      await _settle(tester);

      timer = (await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getById(timerId),
      ))!;
      expect(timer.status, RestTimerStatus.canceled);
      expect(scheduler.cancels, hasLength(4));
      await _waitForFinder(
        tester,
        find.byKey(TrainingScreen.restStripStartKey),
      );
    });

    _testTrainingScreen(
        'the volume sheet sets the volume Log set starts its rest with', (
      tester,
    ) async {
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      ))!;
      final timerId = (await tester.runAsync<String>(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: workoutExercise.workoutId,
            duration: const Duration(seconds: 90),
          ),
        ),
      ))!;

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId);
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));
      expect(find.byKey(TrainingScreen.restTimerVolumeSliderKey), findsNothing);

      await tester.tap(find.textContaining(RegExp(r'^Rest \d')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Alert volume'), findsOneWidget);

      // Drag the thumb past the slider's start: volume 0.
      await tester.drag(
        find.byKey(TrainingScreen.restTimerVolumeSliderKey),
        const Offset(-1000, 0),
      );
      await _settleRepositoryWork(tester);

      final adjusted = await tester.runAsync(
        () => repositories.restTimers.getById(timerId),
      );
      expect(adjusted?.alertVolume, 0);

      // Close the sheet, stop the rest, and log: the new rest keeps volume 0.
      await tester.tapAt(const Offset(400, 20));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(TrainingScreen.restStripStopKey));
      await _settleRepositoryWork(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      final logged = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise.workoutId,
        ),
      );
      expect(logged?.id, isNot(timerId));
      expect(logged?.alertVolume, 0);
    });

    _testTrainingScreen(
        'keeps in-app rest timer running when alerts are denied', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      ))!;
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.denied,
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        timerBackgroundScheduler: scheduler,
      );

      expect(scheduler.schedules, isEmpty);

      await tester.tap(find.byKey(TrainingScreen.restStripStartKey));
      await _settleRepositoryWork(tester);

      final timer = await tester.runAsync<RestTimerRecord?>(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise.workoutId,
        ),
      );
      expect(timer?.duration, const Duration(seconds: 120));
      expect(timer, isNotNull);
      expect(scheduler.schedules.map((schedule) => schedule.timerId),
          <String>[timer!.id]);
      expect(
        _inRestStrip(find.textContaining('Background timer alerts are off')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(_crossfade);
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));
    });

    _testTrainingScreen(
        'an expired persisted timer plays no cue and writes its end once',
        (tester) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      ))!;
      final player = _RecordingTimerCuePlayer();
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final timerId = (await tester.runAsync<String>(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: workoutExercise.workoutId,
            duration: const Duration(seconds: 1),
            alertVolume: 0.25,
          ),
          now: DateTime.utc(2020),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        timerCuePlayer: player,
        timerBackgroundScheduler: scheduler,
        enableRestTimerTicker: true,
      );
      await _waitForCancels(tester, scheduler, 1);
      await tester.pump(const Duration(seconds: 2));
      await _settleRepositoryWork(tester);

      final timer = await tester.runAsync(
        () => repositories.restTimers.getById(timerId),
      );
      expect(player.played, isEmpty);
      expect(timer?.status, RestTimerStatus.expired);
      expect(timer?.alertFiredAt, isNotNull);
      expect(scheduler.cancels, <String>[timerId]);
    });

    _testTrainingScreen(
        'the rest strip and its ticker survive a Log set auto-advance',
        (tester) async {
      // Regression for: swapping `_stateFuture` on auto-select-next-set
      // used to drop the Training Screen body to `SizedBox.expand()` for a
      // frame, unmounting the rest timer and cancelling its `Timer.periodic`.
      // Runs the PRODUCTION ticker path (`enableRestTimerTicker: true`).
      final benchWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final benchWorkoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(benchWorkoutExerciseId),
      ))!;
      final rowWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise.workoutId,
          name: 'Barbell Row',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      // A group with >= 2 members is what makes the save auto-advance.
      await tester.runAsync(
        () => repositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: benchWorkoutExercise.workoutId,
            name: 'A1 superset',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              benchWorkoutExerciseId,
              rowWorkoutExerciseId,
            ],
          ),
        ),
      );
      // A live, far-from-expiry rest timer: its ticker is actively running.
      await tester.runAsync<String>(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: benchWorkoutExercise.workoutId,
            duration: const Duration(hours: 1),
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId,
        enableRestTimerTicker: true,
      );
      await _waitForFinder(
        tester,
        find.byKey(TrainingScreen.restStripStopKey),
      );

      // Capture the strip's State identity BEFORE the advance. If the strip
      // is unmounted and remounted, this State (and its ticker) is replaced.
      final stripStateBefore = _restStripState(tester);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      // Auto-advance lands on the grouped exercise once the Log set's writes
      // finish in real time.
      await _waitForFinderAfterRepositoryWork(tester, find.text('Barbell Row'));

      // The strip is still on screen and it is the SAME State object: the
      // ticker was never torn down.
      expect(find.byKey(TrainingScreen.restStripKey), findsOneWidget);
      final stripStateAfter = _restStripState(tester);
      expect(
        identical(stripStateBefore, stripStateAfter),
        isTrue,
        reason: 'The rest strip State (and its ticker) must survive the '
            'Log set auto-advance to the next grouped exercise.',
      );

      await _disposeWidgetTree(tester);
    });

    _testTrainingScreen(
        'after a superset Log set the scheduled texts name the next member and '
        'its next Set; opening another exercise sends no new schedule',
        (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final benchWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final benchWorkoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(benchWorkoutExerciseId),
      ))!;
      final rowWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise.workoutId,
          name: 'Barbell Row',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final rowWorkoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(rowWorkoutExerciseId),
      ))!;
      // Row already has a Performed Set, so its next Set is Set 2.
      await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: rowWorkoutExercise.workoutId,
          exerciseId: rowWorkoutExercise.exerciseId,
          position: 0,
          load: '60',
          reps: '8',
          isCompleted: true,
        ),
      );
      await tester.runAsync(
        () => repositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: benchWorkoutExercise.workoutId,
            name: 'A1 superset',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              benchWorkoutExerciseId,
              rowWorkoutExerciseId,
            ],
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId,
        timerBackgroundScheduler: scheduler,
      );

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);
      await _waitForFinder(tester, find.text('Barbell Row'));

      final schedule = scheduler.schedules.single;
      expect(schedule.title, 'Rest timer');
      expect(schedule.countdownLabel, 'Rest');
      expect(schedule.body, 'Rest over');
      expect(schedule.getReadyText, 'Get ready · Barbell Row · Set 2');
      expect(schedule.prepareText, 'Barbell Row · Set 2 in 0:03');

      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);
      await tester.tap(
        find.byKey(TrainingScreen.navigationItemKey(benchWorkoutExerciseId)),
      );
      await _pumpDrawerAnimation(tester);
      await _settleRepositoryWork(tester);

      expect(scheduler.schedules, hasLength(1));

      await _disposeWidgetTree(tester);
    });

    _testTrainingScreen(
        'the scheduled texts count this Log set when no other exercise has a '
        'plan', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final benchWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId,
        timerBackgroundScheduler: scheduler,
      );

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForSchedules(tester, scheduler, 1);

      expect(
        scheduler.schedules.single.prepareText,
        'Bench Press · Set 2 in 0:03',
      );

      await _disposeWidgetTree(tester);
    });

    _testTrainingScreen(
        'the scheduled texts name the next exercise with a plan when this one '
        'has no Planned Set left', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final benchWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final benchWorkoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(benchWorkoutExerciseId),
      ))!;
      final rowWorkoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise.workoutId,
          name: 'Barbell Row',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final rowWorkoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(rowWorkoutExerciseId),
      ))!;
      await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: rowWorkoutExercise.workoutId,
          exerciseId: rowWorkoutExercise.exerciseId,
          position: 0,
          load: '60',
          reps: '8',
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId,
        timerBackgroundScheduler: scheduler,
      );

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForSchedules(tester, scheduler, 1);

      expect(
        scheduler.schedules.single.prepareText,
        'Barbell Row · Set 1 in 0:03',
      );

      await _disposeWidgetTree(tester);
    });

    group('rest phases and cues', () {
      late String workoutExerciseId;
      late String workoutId;
      late _RecordingTimerCuePlayer player;
      late _RecordingTimerBackgroundScheduler scheduler;

      setUp(() {
        player = _RecordingTimerCuePlayer();
        scheduler = _RecordingTimerBackgroundScheduler(
          TimerBackgroundPermissionStatus.granted,
        );
      });

      /// A rest of [duration] with [remaining] left by the test's clock, and a
      /// Training Screen open on it. Returns the rest's id and deadline.
      Future<({String id, DateTime deadline})> openOnRest(
        WidgetTester tester, {
        required Duration duration,
        required Duration remaining,
        double alertVolume = 1,
        SettingsRepository? settingsRepository,
        TextScaler? textScaler,
        Size surfaceSize = const Size(800, 1600),
        bool liveSets = false,
      }) async {
        workoutExerciseId = (await tester.runAsync(
          () => _createWorkoutExercise(
            repositories,
            name: 'Bench Press',
            type: ExerciseType(
              const <DimensionId>[DimensionId.load, DimensionId.reps],
            ),
          ),
        ))!;
        workoutId = (await tester.runAsync(
          () => repositories.workoutExercises.getById(workoutExerciseId),
        ))!
            .workoutId;
        // Inside `runAsync`, clock.now() is real time; rows must line up with
        // the time `tester.pump` advances. The column stores whole seconds, so
        // the deadline starts on one: up to 1 s more than [remaining] is left.
        final exact = clock.now().toUtc().add(remaining);
        final deadline = exact.add(
          Duration(
            microseconds:
                -exact.microsecondsSinceEpoch % Duration.microsecondsPerSecond,
          ),
        );
        final id = (await tester.runAsync(
          () => repositories.restTimers.start(
            RestTimerDraft(
              workoutId: workoutId,
              duration: duration,
              alertVolume: alertVolume,
            ),
            now: deadline.subtract(duration),
          ),
        ))!;
        await _pumpTrainingScreen(
          tester,
          repositories,
          workoutExerciseId,
          timerCuePlayer: player,
          timerBackgroundScheduler: scheduler,
          enableRestTimerTicker: true,
          settingsRepository: settingsRepository,
          textScaler: textScaler,
          surfaceSize: surfaceSize,
          liveSets: liveSets,
        );
        await _settleRepositoryWork(tester);
        await _waitForFinder(tester, find.byKey(TrainingScreen.restStripKey));
        return (id: id, deadline: deadline);
      }

      Finder richText(String text) => find.text(text, findRichText: true);

      _testTrainingScreen(
          "CUJ 3: the strip's texts at 0:10, 0:03 and 0:00, and the cue order",
          (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(minutes: 2),
          remaining: const Duration(seconds: 12),
        );

        await _pumpToRemaining(tester, rest.deadline, _s(11));
        expect(find.text('Rest 0:11'), findsOneWidget);
        expect(find.byKey(RestStrip.elapsedBarKey), findsOneWidget);
        expect(player.played, isEmpty);

        await _pumpToRemaining(tester, rest.deadline, _s(10));
        expect(richText('Get ready · 0:10'), findsOneWidget);
        expect(find.byKey(RestStrip.elapsedBarKey), findsNothing);
        expect(player.played, <TimerCue>[TimerCue.getReady]);

        await _pumpToRemaining(tester, rest.deadline, _s(3));
        expect(richText('Get ready · 0:03'), findsOneWidget);
        expect(
            player.played, <TimerCue>[TimerCue.getReady, TimerCue.countdown]);

        await _pumpToRemaining(tester, rest.deadline, _s(2));
        expect(richText('Get ready · 0:02'), findsOneWidget);
        await _pumpToRemaining(tester, rest.deadline, _s(1));
        expect(richText('Get ready · 0:01'), findsOneWidget);

        await _pumpToRemaining(tester, rest.deadline, Duration.zero);
        expect(find.text('Rest over'), findsOneWidget);
        expect(find.text('+0:00'), findsOneWidget);
        expect(player.played, <TimerCue>[
          TimerCue.getReady,
          TimerCue.countdown,
          TimerCue.tick,
          TimerCue.tick,
          TimerCue.end,
        ]);

        // The mark reads expired and keeps counting up, and plays nothing.
        await _waitForCancels(tester, scheduler, 1);
        await _pumpToRemaining(tester, rest.deadline, -_s(2));
        expect(find.text('Rest over'), findsOneWidget);
        expect(find.text('+0:02'), findsOneWidget);
        expect(player.played, hasLength(5));
        expect(scheduler.cancels, <String>[rest.id]);
        expect(player.prepares, 1);
      });

      _testTrainingScreen(
          'the digits read 0:03 when the countdown cue plays, at the volume of '
          'the row, once', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 5),
          alertVolume: 0.5,
        );

        await _pumpToRemaining(
          tester,
          rest.deadline,
          _s(3) + const Duration(milliseconds: 1),
        );
        expect(player.played, isEmpty);
        expect(richText('Get ready · 0:04'), findsOneWidget);

        await _pumpToRemaining(tester, rest.deadline, _s(3));
        expect(player.played, <TimerCue>[TimerCue.countdown]);
        expect(player.volumes, <double>[0.5]);
        expect(richText('Get ready · 0:03'), findsOneWidget);

        await _pumpToRemaining(
          tester,
          rest.deadline,
          _s(2) + const Duration(milliseconds: 500),
        );
        expect(player.played, <TimerCue>[TimerCue.countdown]);
        final timer = await tester.runAsync(
          () => repositories.restTimers.getById(rest.id),
        );
        expect(timer?.status, RestTimerStatus.running);
      });

      _testTrainingScreen(
          'sounds off plays nothing and still changes the strip',
          (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 11),
          settingsRepository: InMemorySettingsRepository(
            AppSettings.defaults.copyWith(restTimerSoundsEnabled: false),
          ),
        );

        await _pumpToRemaining(tester, rest.deadline, _s(10));
        expect(richText('Get ready · 0:10'), findsOneWidget);
        await _pumpToRemaining(tester, rest.deadline, _s(3));
        expect(richText('Get ready · 0:03'), findsOneWidget);
        await _pumpToRemaining(tester, rest.deadline, Duration.zero);
        expect(find.text('Rest over'), findsOneWidget);
        await _waitForCancels(tester, scheduler, 1);

        expect(player.played, isEmpty);
      });

      _testTrainingScreen(
          'with the lifecycle paused no cue plays and no end is written; '
          'coming back writes it once', (tester) async {
        final binding = tester.binding;
        addTearDown(() {
          // Only valid steps: a live AppLifecycleListener asserts on the rest.
          if (binding.lifecycleState == AppLifecycleState.paused) {
            binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          }
          if (binding.lifecycleState == AppLifecycleState.hidden) {
            binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          }
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        });
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 5),
        );
        await tester.pump(const Duration(seconds: 1));

        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);

        await tester.pump(const Duration(seconds: 7));
        await _settleRepositoryWork(tester);
        expect(player.played, isEmpty);
        expect(scheduler.cancels, isEmpty);

        binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await _waitForCancels(tester, scheduler, 1);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();

        expect(scheduler.cancels, <String>[rest.id]);
        expect(find.text('Rest over'), findsOneWidget);
        expect(player.played, isEmpty);
      });

      _testTrainingScreen(
          'kill and reopen at 0:05 plays the countdown, ticks and end, but no '
          'get ready', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 5),
        );

        await _pumpToRemaining(tester, rest.deadline, Duration.zero);

        expect(player.played, <TimerCue>[
          TimerCue.countdown,
          TimerCue.tick,
          TimerCue.tick,
          TimerCue.end,
        ]);
      });

      _testTrainingScreen(
          'reopen after 0:00 shows Rest over with the right elapsed time, plays '
          'no cue and writes its end once', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: -8),
        );
        await _waitForCancels(tester, scheduler, 1);

        expect(find.text('Rest over'), findsOneWidget);
        await _pumpToRemaining(tester, rest.deadline, -_s(12));
        expect(find.text('+0:12'), findsOneWidget);
        await _pumpToRemaining(tester, rest.deadline, -_s(13));
        expect(find.text('+0:13'), findsOneWidget);
        expect(player.played, isEmpty);
        expect(scheduler.cancels, <String>[rest.id]);

        final entries = await tester.runAsync(
          () => repositories.activityLog.listEntries(),
        );
        // The start and the mark.
        expect(
            entries!.where((entry) => entry.entityId == rest.id), hasLength(2));
      });

      _testTrainingScreen('Stop clears Rest over', (tester) async {
        await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: -7),
        );
        await _waitForCancels(tester, scheduler, 1);
        expect(find.text('Rest over'), findsOneWidget);

        await tester.tap(find.byKey(TrainingScreen.restStripStopKey));
        await _waitForCancels(tester, scheduler, 2);
        await _waitForFinder(
          tester,
          find.byKey(TrainingScreen.restStripStartKey),
        );

        expect(find.text('Rest over'), findsNothing);
        expect(player.played, isEmpty);
      });

      _testTrainingScreen(
          'Log set with Rest after Off during Rest over returns to idle after '
          'the confirmation', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: -7),
          liveSets: true,
        );
        await _waitForCancels(tester, scheduler, 1);
        expect(find.text('Rest over'), findsOneWidget);

        for (var step = 0; step < 8; step += 1) {
          await tester.tap(find.byKey(TrainingScreen.restAfterDecrementKey));
        }
        await tester.pump();
        expect(_restText(tester), 'Off');
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          '100',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
          '5',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _waitForFinder(
          tester,
          find.byKey(TrainingScreen.saveSetConfirmationKey),
        );
        for (var settled = 0; settled < 5; settled += 1) {
          await _settleRepositoryWork(tester);
        }

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(TrainingScreen.restStripStartKey), findsOneWidget);
        expect(find.text('Rest over'), findsNothing);
        expect(
          scheduler.cancels,
          <String>[rest.id],
          reason: 'Log set with Rest after Off leaves the old timer alone.',
        );
      });

      _testTrainingScreen(
          'a route over the screen: no cue, no end written, in-app cues off; '
          'popping writes the end once', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 6),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(scheduler.inAppTimerCues, <bool>[true]);

        unawaited(
          Navigator.of(tester.element(find.byType(TrainingScreen))).push(
            MaterialPageRoute<void>(
              builder: (context) => const Scaffold(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await _pumpToRemaining(tester, rest.deadline, -_s(1));
        await _settleRepositoryWork(tester);

        expect(player.played, isEmpty);
        expect(scheduler.inAppTimerCues, <bool>[true, false]);
        expect(scheduler.cancels, isEmpty);
        final covered = await tester.runAsync(
          () => repositories.restTimers.getById(rest.id),
        );
        expect(covered?.status, RestTimerStatus.running);

        Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(seconds: 1));
        await _waitForCancels(tester, scheduler, 1);
        await tester.pump(const Duration(seconds: 1));
        await _settleRepositoryWork(tester);

        expect(scheduler.cancels, <String>[rest.id]);
        // True on the pop while the row still runs, false once its end is
        // written.
        expect(scheduler.inAppTimerCues, <bool>[true, false, true, false]);
        expect(player.played, isEmpty);
        final popped = await tester.runAsync(
          () => repositories.restTimers.getById(rest.id),
        );
        expect(popped?.status, RestTimerStatus.expired);
      });

      _testTrainingScreen(
          'a current strip with no rest leaves the cues of another Workout\'s '
          'rest to native', (tester) async {
        // The rest runs in another Workout, so this strip has no row.
        final otherExerciseId = (await tester.runAsync(
          () => _createWorkoutExercise(
            repositories,
            name: 'Squat',
            type: ExerciseType(
              const <DimensionId>[DimensionId.load, DimensionId.reps],
            ),
          ),
        ))!;
        final otherWorkoutId = (await tester.runAsync(
          () => repositories.workoutExercises.getById(otherExerciseId),
        ))!
            .workoutId;
        await tester.runAsync(
          () => repositories.restTimers.start(
            RestTimerDraft(
              workoutId: otherWorkoutId,
              duration: const Duration(seconds: 20),
              alertVolume: 1,
            ),
            now: clock.now().toUtc(),
          ),
        );
        workoutExerciseId = (await tester.runAsync(
          () => _createWorkoutExercise(
            repositories,
            name: 'Bench Press',
            type: ExerciseType(
              const <DimensionId>[DimensionId.load, DimensionId.reps],
            ),
          ),
        ))!;

        await _pumpTrainingScreen(
          tester,
          repositories,
          workoutExerciseId,
          timerCuePlayer: player,
          timerBackgroundScheduler: scheduler,
          enableRestTimerTicker: true,
        );
        await _settleRepositoryWork(tester);
        await _waitForFinder(tester, find.byKey(TrainingScreen.restStripKey));
        await tester.pump(const Duration(seconds: 1));

        expect(scheduler.inAppTimerCues, isNotEmpty);
        expect(scheduler.inAppTimerCues, everyElement(isFalse));
      });

      _testTrainingScreen(
          'in-app cues go off when the running row ends, on the same route',
          (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 4),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(scheduler.inAppTimerCues, <bool>[true]);

        await _pumpToRemaining(tester, rest.deadline, -_s(1));
        await _waitForCancels(tester, scheduler, 1);
        await tester.pump(const Duration(seconds: 1));
        await _settleRepositoryWork(tester);

        expect(scheduler.inAppTimerCues, <bool>[true, false]);
        // iOS keeps an end notification that already fired silent by its
        // cancel, once the claim is off: the cancel must get there first.
        expect(
          scheduler.cueCalls,
          <String>['inAppCues:true', 'cancel:${rest.id}', 'inAppCues:false'],
        );
      });

      _testTrainingScreen(
          'a −15 s that reaches zero plays the end once and reads Rest over',
          (tester) async {
        await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 10),
        );
        await _waitForFinder(
            tester, find.byKey(TrainingScreen.restStripStopKey));

        await tester.tap(
          find.byKey(TrainingScreen.restStripAdjustKey(-15)),
        );
        for (var settled = 0; settled < 5; settled += 1) {
          await _settleRepositoryWork(tester);
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pump(const Duration(seconds: 1));
        await _settleRepositoryWork(tester);
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Rest over'), findsOneWidget);
        expect(
          player.played.where((cue) => cue == TimerCue.end),
          hasLength(1),
        );
      });

      _testTrainingScreen(
          'phase changes are announced once each, and never the digits',
          (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 11),
        );
        // The first row sets the baseline.
        expect(tester.takeAnnouncements(), isEmpty);

        await _pumpToRemaining(tester, rest.deadline, _s(10));
        await tester.pump();
        await _pumpToRemaining(tester, rest.deadline, _s(3));
        await _pumpToRemaining(tester, rest.deadline, _s(2));
        await _pumpToRemaining(tester, rest.deadline, Duration.zero);
        await tester.pump();
        await _waitForCancels(tester, scheduler, 1);
        await _pumpToRemaining(tester, rest.deadline, -_s(2));

        expect(
          tester.takeAnnouncements().map((entry) => entry.message),
          <String>['Get ready', 'Rest over'],
        );
      });

      _testTrainingScreen('the first row at Rest over announces nothing',
          (tester) async {
        await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: -7),
        );
        await _waitForCancels(tester, scheduler, 1);
        await tester.pump(const Duration(seconds: 1));

        expect(find.text('Rest over'), findsOneWidget);
        expect(tester.takeAnnouncements(), isEmpty);
      });

      _testTrainingScreen(
          "the strip's height is stable across resting, get ready and over",
          (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 11),
        );
        double height() =>
            tester.getSize(find.byKey(TrainingScreen.restStripKey)).height;

        await _pumpToRemaining(tester, rest.deadline, _s(10) + _s(1) ~/ 2);
        expect(find.byKey(RestStrip.elapsedBarKey), findsOneWidget);
        final resting = height();

        await _pumpToRemaining(tester, rest.deadline, _s(10));
        expect(richText('Get ready · 0:10'), findsOneWidget);
        expect(height(), resting);

        await _pumpToRemaining(tester, rest.deadline, Duration.zero);
        expect(find.text('Rest over'), findsOneWidget);
        expect(height(), resting);
      });

      _testTrainingScreen(
          'at textScaler 2.0 on a 360 wide surface, get ready and over do not '
          'overflow', (tester) async {
        final rest = await openOnRest(
          tester,
          duration: const Duration(seconds: 20),
          remaining: const Duration(seconds: 11),
          textScaler: const TextScaler.linear(2),
          surfaceSize: const Size(360, 1600),
        );

        await _pumpToRemaining(tester, rest.deadline, _s(10));
        expect(richText('Get ready · 0:10'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await _pumpToRemaining(tester, rest.deadline, Duration.zero);
        expect(find.text('Rest over'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    _testTrainingScreen('saves comments RPE and alternating unilateral sides', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bulgarian Split Squat',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
          isUnilateral: true,
          usesRpe: true,
        ),
      );
      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      expect(find.byKey(TrainingScreen.commentFieldKey), findsOneWidget);
      expect(find.byKey(TrainingScreen.sideFieldKey), findsOneWidget);
      expect(find.byKey(TrainingScreen.rpeFieldKey), findsOneWidget);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '24',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.commentFieldKey),
        'Smooth left',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.rpeFieldKey),
        '7.5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '24',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.commentFieldKey),
        'Smooth right',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      final sets = await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(
          workoutExercise!.workoutId,
        ),
      );
      final logs = await tester.runAsync(
        repositories.activityLog.listEntries,
      );

      expect(sets, hasLength(2));
      expect(sets![0].comment, 'Smooth left');
      expect(sets[0].side, SetSide.left);
      expect(sets[0].rpe, 7.5);
      expect(sets[1].comment, 'Smooth right');
      expect(sets[1].side, SetSide.right);
      expect(sets[1].rpe, isNull);
      expect(
        logs!
            .where(
              (entry) =>
                  entry.entityTable == AppDatabase.loggedSetsTable &&
                  entry.entityId == sets[0].id &&
                  entry.afterImage?['comment'] == 'Smooth left' &&
                  entry.afterImage?['side'] == 'left' &&
                  entry.afterImage?['rpe'] == 7.5,
            )
            .length,
        1,
      );
    });

    for (final ended in <bool>[false, true]) {
      _testTrainingScreen(
          'CUJ 11: the Navigation Panel shows each exercise\'s progress'
          '${ended ? ' and no Now on an ended Workout' : ' and Now'}', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final incline = await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            name: 'Incline Press',
            planned: List<LoggedSet>.filled(3, _repsValues('8')),
            performedCount: 2,
            endedAt: ended ? DateTime.utc(2026, 11, 2, 7) : null,
          ),
        );
        final workoutId = incline!.workoutId;
        final pullUp = await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            workoutId: workoutId,
            name: 'Pull-Up',
            planned: List<LoggedSet>.filled(3, _repsValues('8')),
            performedCount: 2,
          ),
        );
        final pushdown = await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            workoutId: workoutId,
            name: 'Triceps Pushdown',
            planned: List<LoggedSet>.filled(2, _repsValues('12')),
          ),
        );
        final curl = await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            workoutId: workoutId,
            name: 'Dumbbell Curl',
            planned: List<LoggedSet>.filled(2, _repsValues('10')),
            performedCount: 2,
          ),
        );
        await tester.runAsync(
          () => repositories.exerciseGroups.create(
            ExerciseGroupDraft(
              workoutId: workoutId,
              name: 'Superset A',
              colorHex: '#2F6FED',
              workoutExerciseIds: <String>[
                incline.workoutExerciseId,
                pullUp!.workoutExerciseId,
              ],
            ),
          ),
        );

        await _pumpTrainingScreen(
          tester,
          repositories,
          pushdown!.workoutExerciseId,
        );
        await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
        await _pumpDrawerAnimation(tester);

        Finder inRow(String workoutExerciseId, Finder matching) {
          return find.descendant(
            of: find.byKey(TrainingScreen.navigationItemKey(workoutExerciseId)),
            matching: matching,
          );
        }

        // The same count text as the Workout screen's cards.
        expect(
          inRow(incline.workoutExerciseId, find.text('2/3 sets')),
          findsOneWidget,
        );
        expect(
          inRow(pullUp!.workoutExerciseId, find.text('2/3 sets')),
          findsOneWidget,
        );
        expect(
          inRow(pushdown.workoutExerciseId, find.text('0/2 sets')),
          findsOneWidget,
        );
        expect(
            inRow(curl!.workoutExerciseId, find.text('Done')), findsOneWidget);
        expect(
          inRow(curl.workoutExerciseId, find.byIcon(Icons.check)),
          findsOneWidget,
        );
        // Now is on the superset's first row, not on the open exercise.
        expect(
          inRow(incline.workoutExerciseId, find.text('Now')),
          ended ? findsNothing : findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(TrainingScreen.navigationPanelKey),
            matching: find.text('Now'),
          ),
          ended ? findsNothing : findsOneWidget,
        );
        if (!ended) {
          expect(
            find.bySemanticsLabel(RegExp('Incline Press.*Now', dotAll: true)),
            findsOneWidget,
          );
        }
        // The open exercise stays highlighted.
        expect(
          tester
              .widget<ListTile>(
                find.byKey(
                  TrainingScreen.navigationItemKey(pushdown.workoutExerciseId),
                ),
              )
              .selected,
          isTrue,
        );
        expect(
          tester
              .widget<ListTile>(
                find.byKey(
                  TrainingScreen.navigationItemKey(incline.workoutExerciseId),
                ),
              )
              .selected,
          isFalse,
        );
        for (final plan in <_PlanFixture>[incline, pullUp, pushdown, curl]) {
          _expectMinimumTargetSize(
            tester,
            find.byKey(
                TrainingScreen.navigationItemKey(plan.workoutExerciseId)),
          );
        }
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        semantics.dispose();
      });
    }

    _testTrainingScreen(
        'the Navigation Panel works out Now over an archived exercise too', (
      tester,
    ) async {
      // In progress and first in Workout order, so it is Now on the
      // Workout screen, which keeps its card after the archive.
      final archived = await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Archived Press',
          planned: List<LoggedSet>.filled(3, _repsValues('8')),
          performedCount: 1,
        ),
      );
      final row = await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: archived!.workoutId,
          name: 'Cable Row',
          planned: List<LoggedSet>.filled(2, _repsValues('10')),
        ),
      );
      await tester.runAsync(
        () => repositories.exercises.softDelete(archived!.exerciseId),
      );

      await _pumpTrainingScreen(tester, repositories, row!.workoutExerciseId);
      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);

      final panel = find.byKey(TrainingScreen.navigationPanelKey);
      expect(
        find.descendant(of: panel, matching: find.text('Cable Row')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Archived Press')),
        findsNothing,
      );
      // Now belongs to the archived exercise, which has no row here, so
      // the panel does not move it onto Cable Row.
      expect(
        find.descendant(of: panel, matching: find.text('0/2 sets')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Now')),
        findsNothing,
      );
    });

    _testTrainingScreen(
        'navigation drawer lists set counts and jumps exercises', (
      tester,
    ) async {
      final benchWorkoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final benchWorkoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(benchWorkoutExerciseId!),
      );
      final rowWorkoutExerciseId = await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise!.workoutId,
          name: 'Barbell Row',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: benchWorkoutExercise!.workoutId,
          exerciseId: benchWorkoutExercise.exerciseId,
          position: 0,
          load: '80',
          reps: '5',
        ),
      );
      await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: benchWorkoutExercise!.workoutId,
          exerciseId: benchWorkoutExercise.exerciseId,
          position: 1,
          load: '82.5',
          reps: '4',
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId!,
      );

      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);

      expect(find.byKey(TrainingScreen.navigationPanelKey), findsOneWidget);
      expect(find.text('Bench Press'), findsWidgets);
      expect(find.text('Barbell Row'), findsOneWidget);
      // Two Planned Sets and none performed: Bench Press is Now.
      expect(find.text('0/2 sets'), findsOneWidget);
      expect(find.text('No sets'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(
            TrainingScreen.navigationItemKey(benchWorkoutExerciseId),
          ),
          matching: find.text('Now'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(TrainingScreen.navigationItemKey(rowWorkoutExerciseId!)),
      );
      await _pumpDrawerAnimation(tester);

      expect(find.byKey(TrainingScreen.navigationPanelKey), findsNothing);
      expect(find.text('Barbell Row'), findsOneWidget);
      await _disposeWidgetTree(tester);
    });

    test('navigation panel ignores unrelated exercise changes', () async {
      final benchWorkoutExerciseId = await _createWorkoutExercise(
        repositories,
        name: 'Bench Press',
        type: ExerciseType(
          const <DimensionId>[DimensionId.load, DimensionId.reps],
        ),
      );
      final benchWorkoutExercise =
          await repositories.workoutExercises.getById(benchWorkoutExerciseId);
      final unrelatedExerciseId = await repositories.exercises.create(
        ExerciseDraft(
          name: 'Unrelated Curl',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      final emissions = <List<String>>[];
      final subscription = watchNavigationPanelExerciseNamesForTesting(
        repositories,
        benchWorkoutExercise!.workoutId,
      ).listen(emissions.add);
      addTearDown(subscription.cancel);

      await _waitForCondition(
        () => emissions.any((names) => names.contains('Bench Press')),
      );
      await pumpEventQueue(times: 5);
      final initialEmissionCount = emissions.length;

      await repositories.exercises.rename(
        unrelatedExerciseId,
        name: 'Renamed Unrelated Curl',
        actor: 'tester',
      );
      await pumpEventQueue(times: 5);

      expect(emissions, hasLength(initialEmissionCount));
      expect(emissions.last, contains('Bench Press'));

      await repositories.exercises.rename(
        benchWorkoutExercise.exerciseId,
        name: 'Competition Bench Press',
        actor: 'tester',
      );
      await _waitForCondition(
        () =>
            emissions.length > initialEmissionCount &&
            emissions.last.contains('Competition Bench Press'),
      );
    });

    _testTrainingScreen('opens exercise overview from the navigation drawer', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      );
      await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: workoutExercise!.workoutId,
          exerciseId: workoutExercise.exerciseId,
          position: 0,
          load: '80',
          reps: '5',
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
      );
      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);
      await tester.tap(find.byKey(TrainingScreen.overviewButtonKey(
        workoutExerciseId,
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await _waitForFinder(
        tester,
        find.byKey(ExerciseOverviewScreen.historyTabKey),
      );
      expect(find.byKey(ExerciseOverviewScreen.recordsTabKey), findsOneWidget);
      expect(find.text('Bench Press'), findsWidgets);

      await _disposeWidgetTree(tester);
    });

    _testTrainingScreen(
        'creates groups and auto-advances only grouped exercises', (
      tester,
    ) async {
      final benchWorkoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final benchWorkoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(benchWorkoutExerciseId!),
      );
      final rowWorkoutExerciseId = await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise!.workoutId,
          name: 'Barbell Row',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final curlWorkoutExerciseId = await tester.runAsync(
        () => _createWorkoutExerciseInWorkout(
          repositories,
          workoutId: benchWorkoutExercise!.workoutId,
          name: 'Curl',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        benchWorkoutExerciseId!,
      );
      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);
      await tester.tap(find.byKey(TrainingScreen.createGroupButtonKey));
      await tester.pump();
      await tester.enterText(
        find.byKey(TrainingScreen.groupNameFieldKey),
        'A1 superset',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.groupColorFieldKey),
        '#ff8800',
      );
      await tester.ensureVisible(
        find.byKey(
          TrainingScreen.groupMemberCheckboxKey(benchWorkoutExerciseId),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(
          TrainingScreen.groupMemberCheckboxKey(benchWorkoutExerciseId),
        ),
      );
      await tester.ensureVisible(
        find.byKey(
          TrainingScreen.groupMemberCheckboxKey(rowWorkoutExerciseId!),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(
          TrainingScreen.groupMemberCheckboxKey(rowWorkoutExerciseId),
        ),
      );
      await tester.ensureVisible(find.byKey(TrainingScreen.saveGroupButtonKey));
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.saveGroupButtonKey));
      await _settleRepositoryWork(tester);

      final groups = await tester.runAsync(
        () => repositories.exerciseGroups.listActiveForWorkout(
          benchWorkoutExercise!.workoutId,
        ),
      );
      expect(groups, hasLength(1));
      expect(groups!.single.name, 'A1 superset');
      expect(groups.single.colorHex, '#FF8800');

      await tester.tap(
        find.byKey(TrainingScreen.navigationItemKey(benchWorkoutExerciseId)),
      );
      await _pumpDrawerAnimation(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      await _waitForFinder(tester, find.text('Barbell Row'));

      await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
      await _pumpDrawerAnimation(tester);
      await tester.tap(
        find.byKey(TrainingScreen.navigationItemKey(curlWorkoutExerciseId!)),
      );
      await _pumpDrawerAnimation(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '20',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '12',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      await _waitForFinder(tester, find.text('Curl'));
      await _disposeWidgetTree(tester);
    });

    _testTrainingScreen(
        'prefills from the latest prior set and saves a new set', (
      tester,
    ) async {
      final exerciseId = await tester.runAsync(
        () => repositories.exercises.create(
          ExerciseDraft(
            name: 'Bench Press',
            type: ExerciseType(
              const <DimensionId>[DimensionId.load, DimensionId.reps],
            ),
          ),
        ),
      );
      final priorWorkoutId = await tester.runAsync(
        () => repositories.workoutSessions.create(
          WorkoutSessionDraft(
            startedAt: DateTime.utc(2026, 6, 1, 5),
            timezone: 'Australia/Brisbane',
          ),
        ),
      );
      final priorSetId = await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: priorWorkoutId!,
          exerciseId: exerciseId!,
          position: 0,
          load: '82.5',
          reps: '4',
          isCompleted: true,
        ),
      );
      final currentWorkoutId = await tester.runAsync(
        () => repositories.workoutSessions.create(
          WorkoutSessionDraft(
            startedAt: DateTime.utc(2026, 6, 14, 5),
            timezone: 'Australia/Brisbane',
          ),
        ),
      );
      final workoutExerciseId = await tester.runAsync(
        () => repositories.workoutExercises.create(
          WorkoutExerciseDraft(
            workoutId: currentWorkoutId!,
            exerciseId: exerciseId!,
          ),
        ),
      );

      await _pumpTrainingScreen(tester, repositories, workoutExerciseId!);

      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '82.5',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '4',
      );

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '85',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);

      final currentSets = await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(currentWorkoutId!),
      );
      final priorSet = await tester.runAsync(
        () => repositories.sets.getById(priorSetId!),
      );

      expect(currentSets, hasLength(1));
      expect(currentSets!.single.id, isNot(priorSetId));
      expect(currentSets.single.values.load?.entered, '85');
      expect(currentSets.single.values.reps?.entered, '4');
      expect(priorSet?.values.load?.entered, '82.5');
      expect(priorSet?.values.reps?.entered, '4');
    });

    _testTrainingScreen(
      'shows a trophy only for logged sets that become headline records',
      (tester) async {
        final exerciseId = await tester.runAsync(
          () => repositories.exercises.create(
            ExerciseDraft(
              name: 'Bench Press',
              type: ExerciseType(
                const <DimensionId>[DimensionId.load, DimensionId.reps],
              ),
            ),
          ),
        );
        final priorWorkoutId = await tester.runAsync(
          () => repositories.workoutSessions.create(
            WorkoutSessionDraft(
              startedAt: DateTime.utc(2026, 6, 1, 5),
              timezone: 'Australia/Brisbane',
            ),
          ),
        );
        await tester.runAsync(
          () => _createBenchSet(
            repositories,
            workoutId: priorWorkoutId!,
            exerciseId: exerciseId!,
            position: 0,
            load: '90',
            reps: '5',
            isCompleted: true,
            actor: 'agent',
          ),
        );
        final currentWorkoutId = await tester.runAsync(
          () => repositories.workoutSessions.create(
            WorkoutSessionDraft(
              startedAt: DateTime.utc(2026, 6, 14, 5),
              timezone: 'Australia/Brisbane',
            ),
          ),
        );
        final workoutExerciseId = await tester.runAsync(
          () => repositories.workoutExercises.create(
            WorkoutExerciseDraft(
              workoutId: currentWorkoutId!,
              exerciseId: exerciseId!,
            ),
          ),
        );
        final setStream = StreamController<List<LoggedSetRecord>>();
        final recordSetIdsStream = StreamController<Set<String>>();
        addTearDown(setStream.close);
        addTearDown(recordSetIdsStream.close);

        await _emitSets(tester, repositories, currentWorkoutId!, setStream);
        await _pumpTrainingScreen(
          tester,
          repositories,
          workoutExerciseId!,
          setsStream: setStream.stream,
          recordSetIdsStream: recordSetIdsStream.stream,
        );
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _emitRecordSetIds(
          tester,
          repositories,
          exerciseId!,
          recordSetIdsStream,
        );

        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          '85',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
          '5',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _emitRecordSetIds(
          tester,
          repositories,
          exerciseId,
          recordSetIdsStream,
        );

        final nonRecordSet = (await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(currentWorkoutId),
        ))!
            .single;
        await tester.pump(const Duration(milliseconds: 20));
        expect(
          find.byKey(TrainingScreen.recordTrophyKey(nonRecordSet.id)),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          '95',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
          '5',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _emitRecordSetIds(
          tester,
          repositories,
          exerciseId,
          recordSetIdsStream,
        );

        final currentSets = await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(currentWorkoutId),
        );
        final recordSet = currentSets!.singleWhere(
          (set) => set.values.load?.entered == '95',
        );
        await _waitForFinder(
          tester,
          find.byKey(TrainingScreen.recordTrophyKey(recordSet.id)),
        );
        expect(
          find.byKey(TrainingScreen.recordTrophyKey(nonRecordSet.id)),
          findsNothing,
        );
      },
    );

    _testTrainingScreen('hides record trophies when PR tracking is disabled', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      );
      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      );
      final setId = await tester.runAsync(
        () => _createBenchSet(
          repositories,
          workoutId: workoutExercise!.workoutId,
          exerciseId: workoutExercise.exerciseId,
          position: 0,
          load: '100',
          reps: '5',
          isCompleted: true,
        ),
      );
      final sets = await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(
          workoutExercise!.workoutId,
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        setsStream: Stream<List<LoggedSetRecord>>.value(sets!),
        recordSetIdsStream: Stream<Set<String>>.value(<String>{setId!}),
        settingsRepository: InMemorySettingsRepository(
          const AppSettings(prTrackingEnabled: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.byKey(TrainingScreen.recordTrophyKey(setId)), findsNothing);
    });

    _testTrainingScreen(
      'detects log-time trophies through the analytics provider',
      (tester) async {
        final exerciseId = (await tester.runAsync(
          () => repositories.exercises.create(
            ExerciseDraft(
              name: 'Bench Press',
              type: ExerciseType(
                const <DimensionId>[DimensionId.load, DimensionId.reps],
              ),
            ),
          ),
        ))!;
        final priorWorkoutId = (await tester.runAsync(
          () => repositories.workoutSessions.create(
            WorkoutSessionDraft(
              startedAt: DateTime.utc(2026, 6, 1, 5),
              timezone: 'Australia/Brisbane',
            ),
          ),
        ))!;
        await tester.runAsync(
          () => _createBenchSet(
            repositories,
            workoutId: priorWorkoutId,
            exerciseId: exerciseId,
            position: 0,
            load: '90',
            reps: '5',
            actor: 'agent',
          ),
        );
        final currentWorkoutId = (await tester.runAsync(
          () => repositories.workoutSessions.create(
            WorkoutSessionDraft(
              startedAt: DateTime.utc(2026, 6, 14, 5),
              timezone: 'Australia/Brisbane',
            ),
          ),
        ))!;
        final workoutExerciseId = (await tester.runAsync(
          () => repositories.workoutExercises.create(
            WorkoutExerciseDraft(
              workoutId: currentWorkoutId,
              exerciseId: exerciseId,
            ),
          ),
        ))!;
        final plannedSetId = (await tester.runAsync(
          () => _createBenchSet(
            repositories,
            workoutId: currentWorkoutId,
            exerciseId: exerciseId,
            position: 0,
            load: '82.5',
            reps: '5',
          ),
        ))!;
        final setStream = StreamController<List<LoggedSetRecord>>();
        addTearDown(setStream.close);

        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _pumpTrainingScreen(
          tester,
          repositories,
          workoutExerciseId,
          setsStream: setStream.stream,
          useProductionRecordProvider: true,
        );
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        // Log set fills the planned 82.5 kg x 5, the Current Set.
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _pumpFrames(tester);

        expect(
          find.byKey(TrainingScreen.recordTrophyKey(plannedSetId)),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          '85',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
          '5',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(tester, repositories, currentWorkoutId, setStream);
        await _pumpFrames(tester);

        final nonRecordSet = (await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(currentWorkoutId),
        ))!
            .singleWhere((set) => set.values.load?.entered == '85');
        expect(
          find.byKey(TrainingScreen.recordTrophyKey(nonRecordSet.id)),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          '95',
        );
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
          '5',
        );
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settleRepositoryWork(tester);
        await _emitSets(tester, repositories, currentWorkoutId, setStream);

        final recordSet = (await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(currentWorkoutId),
        ))!
            .singleWhere((set) => set.values.load?.entered == '95');
        await _waitForFinder(
          tester,
          find.byKey(TrainingScreen.recordTrophyKey(recordSet.id)),
        );
        expect(
          find.byKey(TrainingScreen.recordTrophyKey(nonRecordSet.id)),
          findsNothing,
        );
        expect(
          find.byKey(TrainingScreen.recordTrophyKey(plannedSetId)),
          findsNothing,
        );

        await _disposeWidgetTree(tester);
      },
    );

    _testTrainingScreen('does not show a trophy for completion-only records', (
      tester,
    ) async {
      final workoutExerciseId = await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Mobility Check',
          type: ExerciseType.empty,
        ),
      );
      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId!),
      );
      final setStream = StreamController<List<LoggedSetRecord>>();
      final recordSetIdsStream = StreamController<Set<String>>();
      addTearDown(setStream.close);
      addTearDown(recordSetIdsStream.close);

      await _emitSets(
          tester, repositories, workoutExercise!.workoutId, setStream);
      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId!,
        setsStream: setStream.stream,
        recordSetIdsStream: recordSetIdsStream.stream,
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settleRepositoryWork(tester);
      await _emitSets(
          tester, repositories, workoutExercise.workoutId, setStream);
      await _emitRecordSetIds(
        tester,
        repositories,
        workoutExercise.exerciseId,
        recordSetIdsStream,
      );

      final loggedSet = (await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(workoutExercise.workoutId),
      ))!
          .single;
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('Completed set'), findsOneWidget);
      expect(
        find.byKey(TrainingScreen.recordTrophyKey(loggedSet.id)),
        findsNothing,
      );
    });

    _testTrainingScreen(
      'audited logging controls expose labels targets and contrast',
      (tester) async {
        for (final theme in <ThemeData>[AppTheme.light(), AppTheme.dark()]) {
          final themeName = theme.brightness.name;
          final semantics = tester.ensureSemantics();
          final benchWorkoutExerciseId = (await tester.runAsync(
            () => _createWorkoutExercise(
              repositories,
              name: 'Bench Press $themeName',
              type: ExerciseType(
                const <DimensionId>[DimensionId.load, DimensionId.reps],
              ),
              isUnilateral: true,
            ),
          ))!;
          final benchWorkoutExercise = await tester.runAsync(
            () => repositories.workoutExercises.getById(
              benchWorkoutExerciseId,
            ),
          );
          final rowWorkoutExerciseId = (await tester.runAsync(
            () => _createWorkoutExerciseInWorkout(
              repositories,
              workoutId: benchWorkoutExercise!.workoutId,
              name: 'Barbell Row $themeName',
              type: ExerciseType(
                const <DimensionId>[DimensionId.load, DimensionId.reps],
              ),
            ),
          ))!;
          final setId = (await tester.runAsync(
            () => _createBenchSet(
              repositories,
              workoutId: benchWorkoutExercise!.workoutId,
              exerciseId: benchWorkoutExercise.exerciseId,
              position: 0,
              load: '80',
              reps: '5',
            ),
          ))!;
          final loggedSet = await tester.runAsync(
            () => repositories.sets.getById(setId),
          );
          final groupName = 'A1 superset $themeName';
          await tester.runAsync(
            () => repositories.exerciseGroups.create(
              ExerciseGroupDraft(
                workoutId: benchWorkoutExercise!.workoutId,
                name: groupName,
                colorHex: '#2F6FED',
                workoutExerciseIds: <String>[
                  benchWorkoutExerciseId,
                  rowWorkoutExerciseId,
                ],
              ),
            ),
          );

          // A running rest, so the strip shows its time and buttons.
          await tester.runAsync(
            () => repositories.restTimers.start(
              RestTimerDraft(
                workoutId: benchWorkoutExercise!.workoutId,
                duration: const Duration(seconds: 90),
              ),
            ),
          );

          await _pumpTrainingScreen(
            tester,
            repositories,
            benchWorkoutExerciseId,
            setsStream: Stream<List<LoggedSetRecord>>.value(
              <LoggedSetRecord>[loggedSet!],
            ),
            theme: theme,
            textScaler: TextScaler.linear(2.0),
          );
          await _waitForFinder(
            tester,
            find.byKey(TrainingScreen.setTileKey(setId)),
          );

          expect(find.semantics.byLabel('Decrease Load'), findsOne);
          expect(find.semantics.byLabel('Increase Load'), findsOne);
          expect(find.semantics.byLabel('Decrease rest'), findsOne);
          expect(find.semantics.byLabel('Increase rest'), findsOne);
          expect(
            find.semantics.byLabel(RegExp(r'Set 1, next, 80 kg x 5')),
            findsOne,
          );
          expect(find.semantics.byLabel('Reorder set'), findsOne);
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  (widget.properties.customSemanticsActions?.keys.any(
                        (action) => action.label == 'Remove planned set',
                      ) ??
                      false),
            ),
            findsOneWidget,
          );
          expect(find.byTooltip('Left side'), findsOneWidget);
          expect(find.byTooltip('Right side'), findsOneWidget);
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.decrementButtonKey(DimensionId.load)),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.incrementButtonKey(DimensionId.load)),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.restAfterDecrementKey),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.restAfterIncrementKey),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.addSetButtonKey),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.addRoundButtonKey),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.reorderHandleKey(setId)),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(TrainingScreen.logSetButtonKey),
          );

          // The rest strip: its time, ±15 s and Stop.
          await _waitForFinder(
            tester,
            find.byKey(TrainingScreen.restStripStopKey),
          );
          expect(
            find.semantics.byLabel(
              RegExp(r'^Rest, 1 minutes (2\d|30) seconds left$'),
            ),
            findsOne,
          );
          expect(find.semantics.byLabel('Rest 15 seconds less'), findsOne);
          expect(find.semantics.byLabel('Rest 15 seconds more'), findsOne);
          expect(find.byTooltip('Stop rest'), findsOneWidget);
          for (final key in <Key>[
            TrainingScreen.restStripAdjustKey(-15),
            TrainingScreen.restStripAdjustKey(15),
            TrainingScreen.restStripStopKey,
          ]) {
            _expectMinimumTargetSize(tester, find.byKey(key));
          }
          // Text scale 2.0: the pinned strip and Log set stay on screen,
          // the strip directly above the button.
          final screen = Offset.zero & tester.view.physicalSize;
          final strip = tester.getRect(find.byKey(TrainingScreen.restStripKey));
          final logSet =
              tester.getRect(find.byKey(TrainingScreen.logSetButtonKey));
          expect(screen.contains(strip.topLeft), isTrue);
          expect(screen.contains(logSet.bottomRight), isTrue);
          expect(strip.bottom, lessThanOrEqualTo(logSet.top));

          await tester.tap(find.byKey(TrainingScreen.navigationPanelButtonKey));
          await _pumpDrawerAnimation(tester);

          expect(
            find.descendant(
              of: find.byKey(TrainingScreen.navigationPanelKey),
              matching: find.textContaining(groupName),
            ),
            // Both members' subtitles and the group's own tile.
            findsNWidgets(3),
          );
          // Barbell Row has no Planned Set, so Log set would not move.
          expect(find.text('$groupName · Round 1 of 1'), findsOneWidget);
          expect(
            find.semantics.byLabel(
              RegExp('Exercise group ${RegExp.escape(groupName)}'),
            ),
            findsWidgets,
          );
          expect(
            find.semantics.byLabel('Group color for $groupName'),
            findsWidgets,
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(
              TrainingScreen.navigationItemKey(benchWorkoutExerciseId),
            ),
          );
          _expectMinimumTargetSize(
            tester,
            find.byKey(
              TrainingScreen.overviewButtonKey(benchWorkoutExerciseId),
            ),
          );

          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          semantics.dispose();
          await _disposeWidgetTree(tester);
        }
      },
    );
  });

  group('log set', () {
    late AppDatabase database;
    late TrainingRepositories repositories;

    setUp(() {
      database = AppDatabase.inMemory();
      repositories = TrainingRepositories(database);
    });

    tearDown(() async {
      await database.close();
    });

    /// Opens Bench Press on the Training Screen and returns its Workout.
    Future<String> openBenchPress(
      WidgetTester tester, {
      TimerBackgroundScheduler? scheduler,
      bool disableAnimations = false,
    }) async {
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
        disableAnimations: disableAnimations,
      );
      await _settle(tester);
      return workoutExercise.workoutId;
    }

    /// Fills the form and taps Log set, without waiting for the write.
    Future<void> fillAndTapLogSet(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '10',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
    }

    /// Logs one Set of Bench Press, returns its Workout once the confirmation
    /// shows.
    Future<String> logOneSet(
      WidgetTester tester, {
      TimerBackgroundScheduler? scheduler,
    }) async {
      final workoutId = await openBenchPress(tester, scheduler: scheduler);
      await fillAndTapLogSet(tester);
      await _settle(tester);
      expect(_inRestStrip(find.text('Set 1 logged')), findsOneWidget);
      expect(_undoInRestStrip, findsOneWidget);
      return workoutId;
    }

    _testTrainingScreen('the Log set confirmation goes after 4 s', (
      tester,
    ) async {
      await logOneSet(tester);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);

      expect(find.text('Set 1 logged'), findsNothing);
      expect(find.text('Undo'), findsNothing);
    });

    _testTrainingScreen(
        'the Log set confirmation goes when the Training Screen closes', (
      tester,
    ) async {
      await logOneSet(tester);

      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Workout')),
              ),
            ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Workout'), findsOneWidget);
      expect(find.text('Set 1 logged'), findsNothing);
      expect(find.text('Undo'), findsNothing);
    });

    _testTrainingScreen(
        'Log set shows its message with Undo in the strip, clear of the '
        'Comment field', (tester) async {
      await logOneSet(tester);

      final strip = tester.getRect(find.byKey(TrainingScreen.restStripKey));
      final comment =
          tester.getRect(find.byKey(TrainingScreen.commentFieldKey));
      expect(strip.overlaps(comment), isFalse);
    });

    _testTrainingScreen('after 4 s the strip shows the rest countdown', (
      tester,
    ) async {
      await logOneSet(tester);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);

      expect(find.text('Set 1 logged'), findsNothing);
      expect(_restStripSeconds(tester), inInclusiveRange(110, 120));
    });

    _testTrainingScreen(
        'Undo clears the message at once, reverts the Set and cancels the rest',
        (tester) async {
      final workoutId = await logOneSet(tester);

      await _tapUndo(tester);
      await tester.pump();
      await tester.pump(_crossfade);

      expect(find.text('Set 1 logged'), findsNothing);
      expect(find.text('Undo'), findsNothing);

      await _settle(tester);
      final sets = (await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(workoutId),
      ))!;
      expect(sets, isEmpty);
      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(workoutId),
      );
      expect(timer, isNull);
      expect(find.byKey(TrainingScreen.restStripStartKey), findsOneWidget);
    });

    _testTrainingScreen(
        'Log set during a running rest shows the confirmation, not the rest', (
      tester,
    ) async {
      await openBenchPress(tester);
      await tester.tap(find.byKey(TrainingScreen.restStripStartKey));
      await _settle(tester);
      expect(_restStripSeconds(tester), inInclusiveRange(110, 120));

      await fillAndTapLogSet(tester);
      await _settle(tester);
      await tester.pump(_crossfade);

      expect(_inRestStrip(find.text('Set 1 logged')), findsOneWidget);
      expect(_undoInRestStrip, findsOneWidget);
      expect(_inRestStrip(find.textContaining(_restCountdown)), findsNothing);
      expect(find.byKey(TrainingScreen.restStripStopKey), findsNothing);
    });

    _testTrainingScreen(
        'at text scale 2.0 a long message wraps and Undo stays 48 x 48', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '0', reps: '10'),
          ),
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
        textScaler: const TextScaler.linear(2.0),
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '26',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      const message = 'Set 1 logged · 2 later sets updated';
      final text = _inRestStrip(find.text(message));
      expect(text, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      final lineTops = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: message.length),
          )
          .map((box) => box.top)
          .toSet();
      expect(lineTops, hasLength(2));
      expect(paragraph.didExceedMaxLines, isFalse);
      _expectMinimumTargetSize(tester, _undoInRestStrip);
    });

    _testTrainingScreen('with animations disabled the swap has no transition', (
      tester,
    ) async {
      await openBenchPress(tester, disableAnimations: true);
      expect(find.byKey(TrainingScreen.restStripStartKey), findsOneWidget);

      await fillAndTapLogSet(tester);
      await tester.pump();

      expect(_inRestStrip(find.text('Set 1 logged')), findsOneWidget);
      expect(find.byKey(TrainingScreen.restStripStartKey), findsNothing);

      await _settle(tester);
      await _tapUndo(tester);
      await tester.pump();

      expect(find.text('Set 1 logged'), findsNothing);
    });

    _testTrainingScreen(
        "Log set's message and its Undo version keep one switcher child", (
      tester,
    ) async {
      await openBenchPress(tester);

      await fillAndTapLogSet(tester);
      // No time passes in these frames, so an outgoing child would stay.
      for (var attempt = 0;
          attempt < 50 && _undoInRestStrip.evaluate().isEmpty;
          attempt += 1) {
        await tester.pump();
        expect(
          find.byKey(TrainingScreen.saveSetConfirmationKey),
          findsOneWidget,
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      await tester.pump();

      expect(_undoInRestStrip, findsOneWidget);
      expect(find.byKey(TrainingScreen.saveSetConfirmationKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    _testTrainingScreen(
        'with alerts denied, the notice waits for Undo to end and shows once', (
      tester,
    ) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.denied,
      );
      final notice = find.textContaining('Background timer alerts are off');

      await logOneSet(tester, scheduler: scheduler);
      expect(notice, findsNothing);

      await fillAndTapLogSet(tester);
      await _settle(tester);
      await tester.pump(_crossfade);
      expect(_inRestStrip(find.text('Set 2 logged')), findsOneWidget);
      expect(_undoInRestStrip, findsOneWidget);
      expect(notice, findsNothing);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);
      expect(find.text('Set 2 logged'), findsNothing);
      expect(_inRestStrip(notice), findsOneWidget);
      expect(_undoInRestStrip, findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(_crossfade);
      expect(notice, findsNothing);
      expect(_restStripSeconds(tester), inInclusiveRange(110, 120));

      await fillAndTapLogSet(tester);
      await _settle(tester);
      await tester.pump(_crossfade);
      expect(_inRestStrip(find.text('Set 3 logged')), findsOneWidget);
      expect(_undoInRestStrip, findsOneWidget);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);
      expect(notice, findsNothing);
      expect(_restStripSeconds(tester), inInclusiveRange(110, 120));
      expect(scheduler.schedules, hasLength(3));
    });

    _testTrainingScreen(
        "Log set during a running rest cancels that rest's schedule before "
        'scheduling the new one', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );

      await logOneSet(tester, scheduler: scheduler);
      final firstRest = scheduler.schedules.single.timerId;
      expect(scheduler.scheduleCalls, <String>['schedule:$firstRest']);

      await fillAndTapLogSet(tester);
      await _settle(tester);

      final secondRest = scheduler.schedules.last.timerId;
      expect(secondRest, isNot(firstRest));
      expect(scheduler.scheduleCalls, <String>[
        'schedule:$firstRest',
        'cancel:$firstRest',
        'schedule:$secondRest',
      ]);
    });

    _testTrainingScreen(
        "a denied Start rest that lands during a Log set waits for Log set's "
        'message to end', (tester) async {
      // Holds the rest's start after the Set is written, so Log set's first
      // message, which has no Undo yet, is showing when Start rest's schedule
      // comes back denied.
      final gate = _RestTimerReadGate();
      final gatedDatabase =
          AppDatabase(NativeDatabase.memory().interceptWith(gate));
      addTearDown(() => tester.runAsync(gatedDatabase.close));
      final gatedRepositories = TrainingRepositories(gatedDatabase);
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          gatedRepositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final scheduler = _HoldFirstScheduleScheduler(
        TimerBackgroundPermissionStatus.denied,
      );
      final notice = find.textContaining('Background timer alerts are off');
      await _pumpTrainingScreen(
        tester,
        gatedRepositories,
        workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await _settle(tester);

      await tester.tap(find.byKey(TrainingScreen.restStripStartKey));
      await _settle(tester);
      expect(scheduler.schedules, hasLength(1));

      gate.arm();
      await fillAndTapLogSet(tester);
      for (var attempt = 0; attempt < 50 && !gate.holding; attempt += 1) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(gate.holding, isTrue);

      scheduler.firstResult.complete(scheduler.status);
      await tester.pump();
      await tester.pump(_crossfade);
      expect(_inRestStrip(find.text('Set 1 logged')), findsOneWidget);
      expect(notice, findsNothing);

      gate.release();
      await _settle(tester);
      await tester.pump(_crossfade);
      expect(_undoInRestStrip, findsOneWidget);
      expect(notice, findsNothing);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);
      expect(_inRestStrip(notice), findsOneWidget);
    });

    _testTrainingScreen(
        'a confirmation requested after the screen is popped raises no error', (
      tester,
    ) async {
      // Holds the rest's start after the Set is written, so Log set's Undo
      // version is requested after the screen has gone.
      final gate = _RestTimerReadGate();
      final gatedDatabase =
          AppDatabase(NativeDatabase.memory().interceptWith(gate));
      addTearDown(() => tester.runAsync(gatedDatabase.close));
      final gatedRepositories = TrainingRepositories(gatedDatabase);
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          gatedRepositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.denied,
      );
      await _pumpTrainingScreen(
        tester,
        gatedRepositories,
        workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await _settle(tester);

      gate.arm();
      await fillAndTapLogSet(tester);
      for (var attempt = 0; attempt < 50 && !gate.holding; attempt += 1) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(gate.holding, isTrue);

      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Workout')),
              ),
            ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TrainingScreen), findsNothing);

      gate.release();
      await _settle(tester);

      expect(scheduler.schedules, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    _testTrainingScreen(
        "A SnackBar shown by another screen floats with its bottom at or above the strip's top",
        (tester) async {
      final workoutId = await openBenchPress(tester);

      final messenger = ScaffoldMessenger.of(
        tester.element(find.byType(TrainingScreen)),
      );
      messenger.showSnackBar(const SnackBar(content: Text('Replaced')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The bar's Material: the SnackBar's own box includes its inset.
      double snackBarBottom() => tester
          .getRect(
            find
                .descendant(
                  of: find.byType(SnackBar),
                  matching: find.byType(Material),
                )
                .first,
          )
          .bottom;
      double stripTop() =>
          tester.getRect(find.byKey(TrainingScreen.restStripKey)).top;

      expect(snackBarBottom(), lessThanOrEqualTo(stripTop()));
      final logModeBottom = snackBarBottom();

      // Update mode's buttons make the pinned area taller, so the inset has
      // to follow the height (not just match it once).
      await fillAndTapLogSet(tester);
      await _settle(tester);
      messenger.hideCurrentSnackBar();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final sets = (await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(workoutId),
      ))!;
      await tester.tap(find.byKey(TrainingScreen.setTileKey(sets.single.id)));
      await tester.pump();
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);

      messenger.showSnackBar(const SnackBar(content: Text('Replaced')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(snackBarBottom(), lessThanOrEqualTo(stripTop()));
      expect(snackBarBottom(), lessThan(logModeBottom));
      expect(tester.takeException(), isNull);
    });

    _testTrainingScreen('the message is a live region, the countdown is not', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await logOneSet(tester);

      expect(
        tester.getSemantics(_inRestStrip(find.text('Set 1 logged'))),
        isSemantics(label: 'Set 1 logged', isLiveRegion: true),
      );

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);

      expect(
        tester.getSemantics(_inRestStrip(find.textContaining(_restCountdown))),
        isSemantics(isLiveRegion: false),
      );
      semantics.dispose();
    });

    _testTrainingScreen(
        'a second tap on Undo inside the crossfade reverts once', (
      tester,
    ) async {
      // A plan's zero rest logs with no rest running, so the only effect of
      // the second tap on this outgoing Undo is its own.
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          rest: Duration.zero,
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      await _tapUndo(tester);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_undoInRestStrip, findsOneWidget);
      await _tapUndo(tester);
      await _settle(tester);
      await tester.pump(_crossfade);

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[false, false, false]);
      expect(find.textContaining("Couldn't undo"), findsNothing);
    });

    /// Deletes a performed Set during a running rest, so "Set deleted" and its
    /// Undo show over the rest, and returns the fixture with the place where
    /// that Undo is drawn: the strip's trailing edge, where Stop comes back.
    Future<({_PlanFixture plan, Offset undoAt})> deleteSetDuringRest(
      WidgetTester tester, {
      bool disableAnimations = false,
    }) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
        disableAnimations: disableAnimations,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.restStripStartKey));
      await _settle(tester);
      expect(find.byKey(TrainingScreen.restStripStopKey), findsOneWidget);
      final stopAt = tester.getCenter(
        find.byKey(TrainingScreen.restStripStopKey),
      );

      await tester.tap(find.byKey(TrainingScreen.setTileKey(plan.setIds[0])));
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.deleteSelectedSetButtonKey));
      await _settle(tester);
      await tester.pump(_crossfade);
      expect(_undoInRestStrip, findsOneWidget);
      // The rest of these tests rely on the two controls overlapping.
      expect(tester.getRect(_undoInRestStrip).contains(stopAt), isTrue);
      return (plan: plan, undoAt: stopAt);
    }

    Future<void> expectRestStillRunning(
      WidgetTester tester,
      _PlanFixture plan,
    ) async {
      await _settle(tester);
      await tester.pump(_undoEndedGrace);
      expect(find.byKey(TrainingScreen.restStripStopKey), findsOneWidget);
      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
      );
      expect(timer?.status, RestTimerStatus.running);
    }

    _testTrainingScreen(
        'a second tap on Undo inside the crossfade leaves the rest running', (
      tester,
    ) async {
      final (:plan, :undoAt) = await deleteSetDuringRest(tester);

      await tester.tapAt(undoAt);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(undoAt);

      await expectRestStillRunning(tester, plan);
      expect(
        find.byKey(TrainingScreen.setTileKey(plan.setIds[0])),
        findsOneWidget,
      );
      expect(find.textContaining("Couldn't undo"), findsNothing);
    });

    _testTrainingScreen(
        'with animations disabled, a second tap where Undo was leaves the '
        'rest running', (tester) async {
      final (:plan, :undoAt) = await deleteSetDuringRest(
        tester,
        disableAnimations: true,
      );

      await tester.tapAt(undoAt);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_undoInRestStrip, findsNothing);
      await tester.tapAt(undoAt);

      await expectRestStillRunning(tester, plan);
    });

    _testTrainingScreen(
        'a late tap on the outgoing Undo reverts, with the rest left running', (
      tester,
    ) async {
      final (:plan, :undoAt) = await deleteSetDuringRest(tester);

      await tester.pump(_confirmationDuration);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(undoAt);

      await expectRestStillRunning(tester, plan);
      expect(
        find.byKey(TrainingScreen.setTileKey(plan.setIds[0])),
        findsOneWidget,
      );
    });

    _testTrainingScreen(
        'a late tap just past the crossfade leaves the Set deleted and the '
        'rest running', (tester) async {
      final (:plan, :undoAt) = await deleteSetDuringRest(tester);

      await tester.pump(_confirmationDuration);
      await tester.pump(_crossfade);
      expect(_undoInRestStrip, findsNothing);
      await tester.tapAt(undoAt);

      await expectRestStillRunning(tester, plan);
      expect(
        find.byKey(TrainingScreen.setTileKey(plan.setIds[0])),
        findsNothing,
      );
    });

    _testTrainingScreen('Stop works once the grace after Undo has passed', (
      tester,
    ) async {
      final (:plan, :undoAt) = await deleteSetDuringRest(tester);

      await tester.tapAt(undoAt);
      await _settle(tester);
      await tester.pump(_undoEndedGrace);
      await tester.tap(find.byKey(TrainingScreen.restStripStopKey));
      await _settle(tester);

      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
      );
      expect(timer, isNull);
      expect(find.byKey(TrainingScreen.restStripStopKey), findsNothing);
    });

    _testTrainingScreen('CUJ 1: logs a planned Set and Undo reverts it', (
      tester,
    ) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          rest: const Duration(seconds: 90),
        ),
      ))!;
      final ids = plan.setIds;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await _settle(tester);

      expect(_rowLabel(tester, ids[0]), 'Set 1, next, 60 kg x 10');
      expect(_rowLabel(tester, ids[1]), 'Set 2, planned, 60 kg x 10');
      expect(_rowLabel(tester, ids[2]), 'Set 3, planned, 60 kg x 10');
      expect(_rowIsHighlighted(tester, ids[0]), isTrue);
      expect(_rowIsHighlighted(tester, ids[1]), isFalse);
      expect(find.byType(Checkbox), findsNothing);
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '10',
      );
      expect(_restText(tester), '1:30');
      expect(_logSetLabel(tester), 'Log set 1 of 3');

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      expect(_rowLabel(tester, ids[0]), 'Set 1, done, 60 kg x 10');
      expect(_rowLabel(tester, ids[1]), 'Set 2, next, 60 kg x 10');
      expect(
        find.descendant(
          of: find.byKey(TrainingScreen.setTileKey(ids[0])),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      expect(find.text('Set 1 logged'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(_logSetLabel(tester), 'Log set 2 of 3');
      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
      );
      expect(timer?.duration, const Duration(seconds: 90));
      expect(timer?.sourceSetId, ids[0]);
      final logged = await tester.runAsync(
        () => repositories.sets.getById(ids[0]),
      );
      expect(logged?.isCompleted, isTrue);
      expect(logged?.plannedRestAfter, const Duration(seconds: 90));

      await _tapUndo(tester);
      await _settle(tester);

      final undone = await tester.runAsync(
        () => repositories.sets.getById(ids[0]),
      );
      expect(undone?.isCompleted, isFalse);
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
        ),
        isNull,
      );
      expect(scheduler.cancels, contains(timer!.id));
      expect(_rowLabel(tester, ids[0]), 'Set 1, next, 60 kg x 10');
      expect(_logSetLabel(tester), 'Log set 1 of 3');
    });

    _testTrainingScreen('CUJ 2: a weight missing from the plan carries', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Incline Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '0', reps: '10'),
          ),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '26',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final sets = (await tester.runAsync(
        () => _setsOf(repositories, plan),
      ))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, false, false]);
      expect(
        sets.map((set) => set.values.load?.entered),
        <String>['26', '26', '26'],
      );
      expect(
        sets.map((set) => set.values.reps?.entered),
        <String>['10', '10', '10'],
      );
      expect(find.text('Set 1 logged · 2 later sets updated'), findsOneWidget);
      expect(_rowLabel(tester, sets[1].id), 'Set 2, next, 26 kg x 10');
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '26',
      );
    });

    _testTrainingScreen('CUJ 4a: a copy-previous placeholder fills once', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Pull-Up',
          type: ExerciseType(const <DimensionId>[DimensionId.reps]),
          planned: List<LoggedSet>.filled(3, _repsValues('0')),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      var sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(
        sets.map((set) => set.values.reps?.entered),
        <String>['8', '8', '8'],
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );

      // The next Log set needs no typing.
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, true, false]);
      expect(sets[1].values.reps?.entered, '8');
    });

    _testTrainingScreen('CUJ 5: a changed rest runs, carries and is remembered',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          rest: const Duration(seconds: 90),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(_restText(tester), '1:30');
      await tester.tap(find.byKey(TrainingScreen.restAfterIncrementKey));
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.restAfterIncrementKey));
      await tester.pump();
      expect(_restText(tester), '2:00');

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
      );
      expect(timer?.duration, const Duration(seconds: 120));
      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(
        sets.map((set) => set.plannedRestAfter),
        List<Duration>.filled(3, const Duration(seconds: 120)),
      );
      expect(_restText(tester), '2:00');
      expect(
        await tester.runAsync(
          () => repositories.sets.findRememberedRest(plan.exerciseId),
        ),
        const Duration(seconds: 120),
      );

      // The next Workout without a planned rest starts Rest after at 2:00.
      await _disposeWidgetTree(tester);
      final nextWorkoutExerciseId = (await tester.runAsync(() async {
        final workoutId = await repositories.workoutSessions.create(
          WorkoutSessionDraft(
            startedAt: DateTime.utc(2026, 11, 3, 6),
            timezone: 'UTC',
          ),
        );
        return repositories.workoutExercises.create(
          WorkoutExerciseDraft(
            workoutId: workoutId,
            exerciseId: plan.exerciseId,
          ),
        );
      }))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        nextWorkoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(_logSetLabel(tester), 'Log set');
      expect(_restText(tester), '2:00');
    });

    _testTrainingScreen('CUJ 7: walks a superset round by round', (
      tester,
    ) async {
      final incline = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Incline Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '26', reps: '10'),
          ),
          rest: Duration.zero,
        ),
      ))!;
      final pullUp = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: incline.workoutId,
          name: 'Pull-Up',
          type: ExerciseType(const <DimensionId>[DimensionId.reps]),
          planned: List<LoggedSet>.filled(3, _repsValues('8')),
          rest: const Duration(seconds: 60),
        ),
      ))!;
      await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: incline.workoutId,
          name: 'Triceps Pushdown',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '20', reps: '12'),
          ),
          rest: Duration.zero,
        ),
      );
      await tester.runAsync(
        () => repositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: incline.workoutId,
            name: 'Superset',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              incline.workoutExerciseId,
              pullUp.workoutExerciseId,
            ],
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        incline.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(
        _contextLine(tester),
        'Superset · Round 1 of 3 · Next: Pull-Up',
      );

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForContextLine(
        tester,
        'Superset · Round 1 of 3 · Next: Incline Press',
      );
      expect(find.widgetWithText(AppBar, 'Pull-Up'), findsOneWidget);

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForContextLine(
        tester,
        'Superset · Round 2 of 3 · Next: Pull-Up',
      );
      expect(find.widgetWithText(AppBar, 'Incline Press'), findsOneWidget);

      for (final next in <String>[
        'Superset · Round 2 of 3 · Next: Incline Press',
        'Superset · Round 3 of 3 · Next: Pull-Up',
        // Only Pull-Up has a Set left, so Log set would not move.
        'Superset · Round 3 of 3',
      ]) {
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _waitForContextLine(tester, next);
      }
      expect(find.byKey(TrainingScreen.nextExerciseButtonKey), findsNothing);

      // The last Set of the round: the screen stays on Pull-Up.
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForContextLine(tester, 'Superset · All rounds done');
      await _settle(tester);
      expect(find.widgetWithText(AppBar, 'Pull-Up'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Next: Triceps Pushdown'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(TrainingScreen.nextExerciseButtonKey));
      await _waitForFinder(
        tester,
        find.widgetWithText(AppBar, 'Triceps Pushdown'),
      );
      await _settle(tester);
      expect(_logSetLabel(tester), 'Log set 1 of 2');
    });

    _testTrainingScreen(
        'CUJ 13: Replace exercise swaps the superset member, and Undo '
        'restores it', (tester) async {
      final fixture = (await tester.runAsync(
        () => _createReplaceFixture(repositories),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        fixture.incline.workoutExerciseId,
        liveSets: true,
        catalogRepository: fixture.catalog,
      );
      await _settle(tester);
      expect(find.widgetWithText(AppBar, 'Incline Press'), findsOneWidget);

      await _chooseReplace(tester, fixture.machinePress.id);

      await _waitForFinder(
        tester,
        find.widgetWithText(AppBar, 'Incline Machine Press'),
      );
      await _settle(tester);
      expect(_inRestStrip(find.text('Replaced')), findsOneWidget);
      expect(_undoInRestStrip, findsOneWidget);
      expect(_logSetLabel(tester), 'Log set 1 of 2');
      // Its own last performed values, not Incline Press's plan.
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '40',
      );
      // Incline Press's planned rest.
      expect(_restText(tester), '1:30');
      expect(
        _contextLine(tester),
        'Superset · Round 2 of 3 · Next: Pull-Up',
      );

      final order = (await tester.runAsync(
        () => _exerciseNamesInOrder(repositories, fixture.incline.workoutId),
      ))!;
      expect(order, <String>[
        'Pull-Up',
        'Incline Machine Press',
        'Incline Press',
      ]);
      final groups = (await tester.runAsync(
        () => repositories.exerciseGroups.listActiveForWorkout(
          fixture.incline.workoutId,
        ),
      ))!;
      expect(groups.single.workoutExerciseIds, hasLength(2));
      expect(
        groups.single.workoutExerciseIds.first,
        fixture.pullUp.workoutExerciseId,
      );
      expect(
        groups.single.workoutExerciseIds,
        isNot(contains(fixture.incline.workoutExerciseId)),
      );

      await _tapUndo(tester);
      await _waitForFinder(
          tester, find.widgetWithText(AppBar, 'Incline Press'));
      await _settle(tester);
      expect(_logSetLabel(tester), 'Log set 2 of 3');
      expect(
        _contextLine(tester),
        'Superset · Round 2 of 3 · Next: Pull-Up',
      );
      final restored = (await tester.runAsync(
        () => _exerciseNamesInOrder(repositories, fixture.incline.workoutId),
      ))!;
      expect(restored, <String>['Pull-Up', 'Incline Press']);
      final inclineSets = (await tester.runAsync(
        () => _setsOf(repositories, fixture.incline),
      ))!;
      expect(inclineSets.map((set) => set.id), fixture.incline.setIds);
      expect(
        inclineSets.map((set) => set.isCompleted),
        <bool>[true, false, false],
      );
    });

    _testTrainingScreen(
        'Replace exercise with one already in the Workout says so and '
        'writes nothing', (tester) async {
      final fixture = (await tester.runAsync(
        () => _createReplaceFixture(repositories),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        fixture.incline.workoutExerciseId,
        liveSets: true,
        catalogRepository: fixture.catalog,
      );
      await _settle(tester);
      final before = (await tester.runAsync(
        () => _workoutSnapshot(repositories, fixture.incline.workoutId),
      ))!;

      await _chooseReplace(tester, fixture.pullUpExercise.id);
      await _settle(tester);

      expect(
        _inRestStrip(find.text('Already in this workout')),
        findsOneWidget,
      );
      expect(_undoInRestStrip, findsNothing);
      expect(find.widgetWithText(AppBar, 'Incline Press'), findsOneWidget);
      final after = (await tester.runAsync(
        () => _workoutSnapshot(repositories, fixture.incline.workoutId),
      ))!;
      expect(after, before);
    });

    _testTrainingScreen(
        'Undo of a Replace that soft-deleted the exercise switches back to it',
        (tester) async {
      final fixture = (await tester.runAsync(
        () => _createUngroupedReplaceFixture(repositories),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        fixture.incline.workoutExerciseId,
        liveSets: true,
        catalogRepository: fixture.catalog,
      );
      await _settle(tester);

      await _chooseReplace(tester, fixture.machinePress.id);
      await _waitForFinder(
        tester,
        find.widgetWithText(AppBar, 'Incline Machine Press'),
      );
      await _settle(tester);
      // Nothing performed: Incline Press left the Workout.
      final replaced = (await tester.runAsync(
        () => _exerciseNamesInOrder(repositories, fixture.incline.workoutId),
      ))!;
      expect(replaced, <String>['Incline Machine Press']);

      await _tapUndo(tester);
      await _waitForFinder(
        tester,
        find.widgetWithText(AppBar, 'Incline Press'),
      );
      await _settle(tester);
      expect(_logSetLabel(tester), 'Log set 1 of 2');
      final restored = (await tester.runAsync(
        () => repositories.workoutExercises.listActiveForWorkout(
          fixture.incline.workoutId,
        ),
      ))!;
      expect(
        restored.map((row) => row.id),
        <String>[fixture.incline.workoutExerciseId],
      );
    });

    _testTrainingScreen(
        'Undo of a Replace whose rows changed since reverts nothing and says '
        'so', (tester) async {
      final fixture = (await tester.runAsync(
        () => _createUngroupedReplaceFixture(repositories),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        fixture.incline.workoutExerciseId,
        liveSets: true,
        catalogRepository: fixture.catalog,
      );
      await _settle(tester);

      await _chooseReplace(tester, fixture.machinePress.id);
      await _waitForFinder(
        tester,
        find.widgetWithText(AppBar, 'Incline Machine Press'),
      );
      await _settle(tester);
      // Another device performs one of the new Planned Sets.
      final newSets = (await tester.runAsync(
        () => repositories.sets.listActiveForWorkout(fixture.incline.workoutId),
      ))!;
      await tester.runAsync(
        () => repositories.sets.setCompleted(
          newSets.first.id,
          isCompleted: true,
          actor: 'sync',
        ),
      );
      await _settle(tester);
      final before = (await tester.runAsync(
        () => _workoutSnapshot(repositories, fixture.incline.workoutId),
      ))!;

      await _tapUndo(tester);
      await _settle(tester);

      expect(
        _inRestStrip(find.text("Couldn't undo: changed since")),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(AppBar, 'Incline Machine Press'),
        findsOneWidget,
      );
      final after = (await tester.runAsync(
        () => _workoutSnapshot(repositories, fixture.incline.workoutId),
      ))!;
      expect(after, before);
    });

    _testTrainingScreen(
        'CUJ 8: one more Set after a 0 s plan starts no timer, then Add set',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Triceps Pushdown',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '20', reps: '12'),
          ),
          rest: Duration.zero,
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(_restText(tester), 'Off');
      for (var i = 0; i < 2; i += 1) {
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settle(tester);
      }
      expect(_logSetLabel(tester), 'Log set');
      expect(_restText(tester), 'Off');

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      var sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets, hasLength(3));
      expect(sets.every((set) => set.isCompleted), isTrue);
      expect(sets[2].values, _loadRepsValues(load: '20', reps: '12'));
      // The extra Set keeps the plan's Off it was shown, so the Set after
      // it shows Off too rather than falling back to 2:00.
      expect(sets[2].plannedRestAfter, Duration.zero);
      expect(_restText(tester), 'Off');
      expect(find.text('Set 3 logged'), findsOneWidget);
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
        ),
        isNull,
      );
      expect(find.widgetWithText(AppBar, 'Triceps Pushdown'), findsOneWidget);
      // The button stays usable.
      expect(
        tester
            .widget<FilledButton>(find.byKey(TrainingScreen.logSetButtonKey))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.byKey(TrainingScreen.addSetButtonKey));
      await _settle(tester);

      sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets, hasLength(4));
      expect(sets[3].isCompleted, isFalse);
      expect(sets[3].values, _loadRepsValues(load: '20', reps: '12'));
      expect(sets[3].plannedRestAfter, Duration.zero);
      expect(_rowLabel(tester, sets[3].id), 'Set 4, next, 20 kg x 12');
      expect(_logSetLabel(tester), 'Log set 4 of 4');
      expect(_restText(tester), 'Off');
    });

    _testTrainingScreen(
        'a rest changed on an unplanned exercise sticks across unchanged Sets',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: const <LoggedSet>[],
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '10',
      );
      expect(_restText(tester), '2:00');
      for (var step = 0; step < 2; step += 1) {
        await tester.tap(find.byKey(TrainingScreen.restAfterIncrementKey));
        await tester.pump();
      }
      expect(_restText(tester), '2:30');

      // Set 1 with the changed rest, then Sets 2 and 3 left at 2:30.
      for (var index = 0; index < 3; index += 1) {
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settle(tester);
        expect(_restText(tester), '2:30');
        final timer = await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
        );
        expect(timer?.duration, const Duration(seconds: 150));
      }

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets, hasLength(3));
      expect(
        sets.map((set) => set.plannedRestAfter),
        List<Duration>.filled(3, const Duration(seconds: 150)),
      );
    });

    _testTrainingScreen('CUJ 9: fixes a logged Set in Update mode', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[
            _loadRepsValues(load: '60', reps: '9'),
            _loadRepsValues(load: '60', reps: '10'),
            _loadRepsValues(load: '60', reps: '10'),
          ],
          performedCount: 1,
        ),
      ))!;
      final ids = plan.setIds;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(_rowLabel(tester, ids[1]), 'Set 2, next, 60 kg x 10');

      await tester.tap(find.byKey(TrainingScreen.setTileKey(ids[0])));
      await tester.pump();

      expect(_rowIsHighlighted(tester, ids[0]), isTrue);
      expect(_rowIsHighlighted(tester, ids[1]), isFalse);
      expect(find.byKey(TrainingScreen.logSetButtonKey), findsNothing);
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);
      expect(
        find.byKey(TrainingScreen.deleteSelectedSetButtonKey),
        findsOneWidget,
      );
      expect(find.byKey(TrainingScreen.notDoneButtonKey), findsOneWidget);
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '9',
      );

      // Update writes the fix and carries nothing.
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '62.5',
      );
      await tester.tap(find.byKey(TrainingScreen.updateSetButtonKey));
      await _settle(tester);
      var sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets[0].values.load?.entered, '62.5');
      expect(sets[1].values.load?.entered, '60');
      expect(find.byKey(TrainingScreen.logSetButtonKey), findsOneWidget);
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );

      // Not done returns it to the plan as the Current Set.
      await tester.tap(find.byKey(TrainingScreen.setTileKey(ids[0])));
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.notDoneButtonKey));
      await _settle(tester);

      sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets[0].isCompleted, isFalse);
      expect(_rowLabel(tester, ids[0]), 'Set 1, next, 62.5 kg x 9');
      expect(_logSetLabel(tester), 'Log set 1 of 3');
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '62.5',
      );
    });

    _testTrainingScreen('Delete in Update mode shows Undo, which restores', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          performedCount: 1,
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.setTileKey(plan.setIds[0])));
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.deleteSelectedSetButtonKey));
      await _settle(tester);

      expect(find.text('Set deleted'), findsOneWidget);
      expect(
          find.byKey(TrainingScreen.setTileKey(plan.setIds[0])), findsNothing);
      expect(_logSetLabel(tester), 'Log set 1 of 1');

      await _tapUndo(tester);
      await _settle(tester);
      expect(
        find.byKey(TrainingScreen.setTileKey(plan.setIds[0])),
        findsOneWidget,
      );
      expect(_logSetLabel(tester), 'Log set 2 of 2');
    });

    _testTrainingScreen('CUJ 10: swiping a planned Set away offers Undo', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
        ),
      ))!;
      final third = plan.setIds[2];

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.drag(
        find.byKey(TrainingScreen.setTileKey(third)),
        const Offset(-700, 0),
      );
      // The slide out, then the resize, before Dismissible reports it.
      for (var frame = 0; frame < 4; frame += 1) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await _settle(tester);

      expect(find.byKey(TrainingScreen.setTileKey(third)), findsNothing);
      expect(find.text('Planned set removed'), findsOneWidget);
      expect(
        (await tester.runAsync(() => repositories.sets.getById(third)))
            ?.deletedAt,
        isNotNull,
      );
      expect(_logSetLabel(tester), 'Log set 1 of 2');

      await _tapUndo(tester);
      await _settle(tester);

      expect(find.byKey(TrainingScreen.setTileKey(third)), findsOneWidget);
      expect(_rowLabel(tester, third), 'Set 3, planned, 60 kg x 10');
      expect(_logSetLabel(tester), 'Log set 1 of 3');
    });

    _testTrainingScreen('a double tap on Log set logs once', (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, false, false]);
    });

    _testTrainingScreen(
        'a second tap after the write but before the superset move is ignored',
        (tester) async {
      // Holds the rest's start after the Set is written, so a second tap
      // lands after the Sets stream shows Set 1 logged but before the
      // screen moves to Pull-Up.
      final gate = _RestTimerReadGate();
      final gatedDatabase =
          AppDatabase(NativeDatabase.memory().interceptWith(gate));
      addTearDown(() => tester.runAsync(gatedDatabase.close));
      final gatedRepositories = TrainingRepositories(gatedDatabase);
      final incline = (await tester.runAsync(
        () => _createPlannedExercise(
          gatedRepositories,
          name: 'Incline Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '26', reps: '10'),
          ),
          rest: const Duration(seconds: 60),
        ),
      ))!;
      final pullUp = (await tester.runAsync(
        () => _createPlannedExercise(
          gatedRepositories,
          workoutId: incline.workoutId,
          name: 'Pull-Up',
          type: ExerciseType(const <DimensionId>[DimensionId.reps]),
          planned: List<LoggedSet>.filled(3, _repsValues('8')),
          rest: const Duration(seconds: 60),
        ),
      ))!;
      await tester.runAsync(
        () => gatedRepositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: incline.workoutId,
            name: 'Superset',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              incline.workoutExerciseId,
              pullUp.workoutExerciseId,
            ],
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        gatedRepositories,
        incline.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      final ids = incline.setIds;

      gate.arm();
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      for (var attempt = 0;
          attempt < 50 &&
              _rowLabel(tester, ids[0]) != 'Set 1, done, 26 kg x 10';
          attempt += 1) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(_rowLabel(tester, ids[0]), 'Set 1, done, 26 kg x 10');
      expect(gate.holding, isTrue);
      expect(find.widgetWithText(AppBar, 'Incline Press'), findsOneWidget);
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      gate.release();
      await _settle(tester);

      final sets =
          (await tester.runAsync(() => _setsOf(gatedRepositories, incline)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, false, false]);
      expect(sets.first.id, ids.first);
      expect(find.widgetWithText(AppBar, 'Pull-Up'), findsOneWidget);
    });

    _testTrainingScreen('a kg plan on an imperial unit setting logs kg', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '5')],
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
        settingsRepository: InMemorySettingsRepository(
          AppSettings.defaults.copyWith(unitSystem: UnitSystem.imperial),
        ),
      );
      await _settle(tester);
      expect(
        tester
            .widget<TextField>(
              find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
            )
            .decoration
            ?.suffixText,
        'kg',
      );

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final logged = (await tester.runAsync(
        () => repositories.sets.getById(plan.setIds.single),
      ))!;
      expect(logged.isCompleted, isTrue);
      expect(logged.values.load?.unit, TrainingUnit.kilogram);
    });

    _testTrainingScreen('Log set on an ended Workout starts no timer', (
      tester,
    ) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '5')],
          rest: const Duration(seconds: 90),
          endedAt: DateTime.utc(2026, 11, 2, 7),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      expect(
        (await tester.runAsync(
          () => repositories.sets.getById(plan.setIds.single),
        ))
            ?.isCompleted,
        isTrue,
      );
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(plan.workoutId),
        ),
        isNull,
      );
    });

    _testTrainingScreen('a hard reject shows "Set not logged"', (tester) async {
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;
      final workoutExercise = (await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '2000',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);
      await tester.pump(_crossfade);

      expect(
        find.text('Set not logged: Load must be no more than 1000 kg.'),
        findsOneWidget,
      );
      expect(find.text('Set 1 logged'), findsNothing);
      expect(
        await tester.runAsync(
          () => repositories.sets.listActiveForWorkout(
            workoutExercise.workoutId,
          ),
        ),
        isEmpty,
      );
    });

    _testTrainingScreen('a sync reloads a clean form but keeps a stepped value',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
        ),
      ))!;
      final current = plan.setIds[0];

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      await tester.runAsync(
        () => repositories.sets.updateValues(
          current,
          values: _loadRepsValues(load: '60', reps: '8'),
          actor: 'sync',
        ),
      );
      await _settle(tester);
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );

      await tester.tap(
        find.byKey(TrainingScreen.incrementButtonKey(DimensionId.load)),
      );
      await tester.pump();
      await tester.runAsync(
        () => repositories.sets.updateValues(
          current,
          values: _loadRepsValues(load: '60', reps: '7'),
          actor: 'sync',
        ),
      );
      await _settle(tester);

      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '62.5',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      expect(_rowLabel(tester, current), 'Set 1, next, 60 kg x 7');
    });

    _testTrainingScreen(
        'Update mode survives a sync and ends when its Set is un-completed',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          performedCount: 1,
        ),
      ))!;
      final ids = plan.setIds;

      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.setTileKey(ids[0])));
      await tester.pump();
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);

      await tester.runAsync(
        () => repositories.sets.updateValues(
          ids[1],
          values: _loadRepsValues(load: '65', reps: '10'),
          actor: 'sync',
        ),
      );
      await _settle(tester);
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);
      expect(_rowLabel(tester, ids[1]), 'Set 2, next, 65 kg x 10');

      await tester.runAsync(
        () => repositories.sets.setCompleted(
          ids[0],
          isCompleted: false,
          actor: 'sync',
        ),
      );
      await _settle(tester);
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsNothing);
      expect(_logSetLabel(tester), 'Log set 1 of 3');
      expect(_rowLabel(tester, ids[0]), 'Set 1, next, 60 kg x 10');
    });

    _testTrainingScreen(
        'text scale 2.0 on a phone keeps the strip and Log set visible', (
      tester,
    ) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '60', reps: '10'),
          ),
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;
      final row = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: bench.workoutId,
          name: 'Barbell Row',
          planned: List<LoggedSet>.filled(
            3,
            _loadRepsValues(load: '50', reps: '10'),
          ),
        ),
      ))!;
      await tester.runAsync(
        () => repositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: bench.workoutId,
            name: 'A1 superset',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              bench.workoutExerciseId,
              row.workoutExerciseId,
            ],
          ),
        ),
      );
      await tester.runAsync(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: bench.workoutId,
            duration: const Duration(minutes: 10),
          ),
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
        textScaler: TextScaler.linear(2.0),
        surfaceSize: const Size(412, 915),
      );
      await _settle(tester);
      await _waitForFinder(tester, find.byKey(TrainingScreen.restStripStopKey));

      expect(tester.takeException(), isNull);
      expect(_contextLine(tester), isNotNull);
      expect(_logSetLabel(tester), 'Log set 2 of 3');
      final screen = Offset.zero & tester.view.physicalSize;
      final strip = tester.getRect(find.byKey(TrainingScreen.restStripKey));
      final logSet = tester.getRect(find.byKey(TrainingScreen.logSetButtonKey));
      expect(screen.contains(strip.topLeft), isTrue);
      expect(screen.contains(logSet.bottomRight), isTrue);
      expect(strip.bottom, lessThanOrEqualTo(logSet.top));
      for (final key in <Key>[
        TrainingScreen.restStripAdjustKey(-15),
        TrainingScreen.restStripAdjustKey(15),
        TrainingScreen.restStripStopKey,
        TrainingScreen.logSetButtonKey,
      ]) {
        _expectMinimumTargetSize(tester, find.byKey(key));
      }
    });
  });

  group('finish workout', () {
    late AppDatabase database;
    late TrainingRepositories repositories;

    setUp(() {
      database = AppDatabase.inMemory();
      repositories = TrainingRepositories(database);
    });

    tearDown(() async {
      await database.close();
    });

    final finishButton = find.byKey(TrainingScreen.finishWorkoutButtonKey);
    final nextButton = find.byKey(TrainingScreen.nextExerciseButtonKey);
    // Covered routes stay in the tree offstage, so these look there too.
    final standIn = find.text(_workoutStandIn, skipOffstage: false);
    // An ExercisePage is a TrainingScreen subtype.
    int trainingScreens() => find
        .byWidgetPredicate(
          (widget) => widget is TrainingScreen,
          skipOffstage: false,
        )
        .evaluate()
        .length;

    Future<void> logSet(WidgetTester tester) async {
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);
    }

    _testTrainingScreen(
        'Finish Workout takes the Next slot once no exercise has a Planned '
        'Set left, and leaves it in Update mode', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '60', reps: '8'),
          ),
          performedCount: 1,
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(finishButton, findsNothing);
      expect(nextButton, findsNothing);

      await logSet(tester);
      await _waitForFinder(tester, finishButton);
      expect(nextButton, findsNothing);
      expect(
        find.descendant(
            of: finishButton, matching: find.text('Finish Workout')),
        findsOneWidget,
      );
      _expectMinimumTargetSize(tester, finishButton);

      // Selecting a Performed Set turns the form to Update mode.
      await tester.tap(find.byKey(TrainingScreen.setTileKey(bench.setIds[0])));
      await tester.pump();
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);
      expect(finishButton, findsNothing);
    });

    _testTrainingScreen(
        'Next, not Finish Workout, while another exercise has a Planned Set',
        (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;
      await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: bench.workoutId,
          name: 'Barbell Row',
          planned: <LoggedSet>[_loadRepsValues(load: '50', reps: '8')],
        ),
      );

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
      );
      await _waitForFinder(tester, nextButton);
      expect(find.text('Next: Barbell Row'), findsOneWidget);
      expect(finishButton, findsNothing);
    });

    _testTrainingScreen(
        'a freshly opened exercise with no Performed Set offers no Finish '
        'Workout', (tester) async {
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(finishButton, findsNothing);
      expect(nextButton, findsNothing);
    });

    _testTrainingScreen('an ended Workout offers no Finish Workout',
        (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
          endedAt: DateTime.utc(2026, 11, 2, 7),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      expect(find.byKey(TrainingScreen.setTileKey(bench.setIds[0])),
          findsOneWidget);
      expect(finishButton, findsNothing);
    });

    _testTrainingScreen(
        'a Workout that ended while the screen was open is not finished '
        'again', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;

      await _pumpFinishHost(tester, repositories, bench);
      await _waitForFinder(tester, finishButton);

      // Ended elsewhere (auto-finish, an agent, sync) after the screen
      // loaded its Workout.
      final endedAt = (await tester.runAsync(() async {
        final workout =
            await repositories.workoutSessions.getById(bench.workoutId);
        final endedAt = workout!.startedAt.add(const Duration(hours: 1));
        await repositories.workoutSessions.updateEndedAt(
          bench.workoutId,
          endedAt: endedAt,
        );
        return endedAt;
      }))!;

      await tester.tap(finishButton);
      await _settle(tester);

      // The fresh read hid Finish Workout and finished nothing.
      expect(finishButton, findsNothing);
      expect(find.byKey(FinishSummarySheet.sheetKey), findsNothing);
      expect(trainingScreens(), 1);
      final workout = await tester.runAsync(
        () => repositories.workoutSessions.getById(bench.workoutId),
      );
      expect(workout!.endedAt, endedAt);
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'Finish Workout ends the Workout, shows the Finish summary, and lands '
        'on the screen that opened the Workout', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;

      await _pumpFinishHost(tester, repositories, bench);
      await _waitForFinder(tester, finishButton);

      // A double tap finishes once and opens one Finish summary.
      await tester.tap(finishButton);
      await tester.tap(finishButton);
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);
      expect(find.byKey(FinishSummarySheet.sheetKey), findsOneWidget);
      final workout = await tester.runAsync(
        () => repositories.workoutSessions.getById(bench.workoutId),
      );
      expect(workout!.endedAt, isNotNull);

      await _closeFinishSummary(
        tester,
        until: () => standIn.evaluate().isEmpty && trainingScreens() == 0,
      );
      expect(standIn, findsNothing);
      expect(trainingScreens(), 0);
      expect(find.byKey(FinishSummarySheet.sheetKey), findsNothing);
      expect(find.text(_openerText), findsOneWidget);
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'Finish Workout leaves every Training Screen of the Workout stacked '
        'above its Workout screen', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;

      // A rest notification's tap opened the exercise again on top.
      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        stack: const <_FinishHostRoute>[
          _FinishHostRoute.workoutScreen,
          _FinishHostRoute.exercisePage,
          _FinishHostRoute.exercisePage,
        ],
      );
      expect(trainingScreens(), 2);
      await _waitForFinder(tester, finishButton);
      await tester.tap(finishButton);
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);

      await _closeFinishSummary(
        tester,
        until: () => standIn.evaluate().isEmpty && trainingScreens() == 0,
      );
      expect(standIn, findsNothing);
      expect(trainingScreens(), 0);
      expect(find.text(_openerText), findsOneWidget);
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'a Training Screen a rest notification opened over another screen '
        'returns to that screen', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;

      // The lifter left the Workout for another screen, then tapped the
      // rest notification, which pushed the exercise over that screen.
      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        stack: const <_FinishHostRoute>[
          _FinishHostRoute.workoutScreen,
          _FinishHostRoute.exercisePage,
          _FinishHostRoute.other,
          _FinishHostRoute.exercisePage,
        ],
      );
      expect(trainingScreens(), 2);
      await _waitForFinder(tester, finishButton);
      await tester.tap(finishButton);
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);

      final other = find.text(_otherScreenText);
      await _closeFinishSummary(
        tester,
        until: () => trainingScreens() == 1 && other.evaluate().isNotEmpty,
      );
      // Only the notification's Training Screen left; the other screen is
      // on top again, with the Workout's own screens still below it.
      expect(other, findsOneWidget);
      expect(trainingScreens(), 1);
      expect(standIn, findsOneWidget);
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'Finish Workout stops a running rest and cancels its notifications',
        (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;
      final timerId = (await tester.runAsync(
        () => repositories.restTimers.start(
          RestTimerDraft(
            workoutId: bench.workoutId,
            sourceSetId: bench.setIds.single,
            duration: const Duration(minutes: 3),
          ),
        ),
      ))!;

      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        timerBackgroundScheduler: scheduler,
      );
      await _waitForFinder(tester, finishButton);
      await tester.tap(finishButton);
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);

      final timer = await tester.runAsync(
        () => repositories.restTimers.getById(timerId),
      );
      expect(timer!.status, RestTimerStatus.canceled);
      expect(scheduler.cancels, contains(timerId));

      await _closeFinishSummary(
        tester,
        until: () => trainingScreens() == 0,
      );
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'logging the plan\'s final Planned Set starts no rest and schedules '
        'nothing', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '60', reps: '8'),
          ),
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await _settle(tester);

      await logSet(tester);
      await _waitForFinder(tester, finishButton);
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, bench)))!;
      expect(sets.every((set) => set.isCompleted), isTrue);
      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
      );
      expect(timer, isNull);
      expect(scheduler.schedules, isEmpty);
      expect(find.byKey(TrainingScreen.restStripStopKey), findsNothing);
    });

    _testTrainingScreen(
        'logging the plan\'s final Planned Set during a rest stops that rest '
        'and cancels its notifications', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(
            2,
            _loadRepsValues(load: '60', reps: '8'),
          ),
          rest: const Duration(minutes: 3),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await _settle(tester);

      // Set 1 starts its rest.
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForSchedules(tester, scheduler, 1);
      final firstRestId = scheduler.schedules.single.timerId;
      await _settle(tester);

      // Set 2, the plan's last, is logged before that rest ends.
      await logSet(tester);
      await _waitForFinder(tester, finishButton);
      await _settle(tester);

      final timer = await tester.runAsync(
        () => repositories.restTimers.getById(firstRestId),
      );
      expect(timer!.status, RestTimerStatus.canceled);
      expect(scheduler.cancels, contains(firstRestId));
      expect(scheduler.schedules, hasLength(1));
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
        ),
        isNull,
      );
      expect(find.byKey(TrainingScreen.restStripStopKey), findsNothing);
    });

    _testTrainingScreen(
        'a freestyle Set still starts its rest, and then offers Finish '
        'Workout', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final workoutExerciseId = (await tester.runAsync(
        () => _createWorkoutExercise(
          repositories,
          name: 'Bench Press',
          type: ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        workoutExerciseId,
        liveSets: true,
        timerBackgroundScheduler: scheduler,
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '100',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForSchedules(tester, scheduler, 1);

      final workoutExercise = await tester.runAsync(
        () => repositories.workoutExercises.getById(workoutExerciseId),
      );
      final timer = await tester.runAsync(
        () => repositories.restTimers.getCurrentForWorkout(
          workoutExercise!.workoutId,
        ),
      );
      expect(timer?.status, RestTimerStatus.running);
      expect(scheduler.schedules.single.timerId, timer!.id);
      await _waitForFinder(tester, finishButton);
    });

    _testTrainingScreen(
        'Finish Workout tapped while Log set still starts its rest finishes '
        'once the Set is logged, and stops that rest', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;

      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        timerBackgroundScheduler: scheduler,
      );
      await _waitForFinder(tester, finishButton);

      // A freestyle Set, then Finish before its rest has started: no real
      // time passes between the taps, so Log set is still awaiting.
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await tester.tap(finishButton);
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, bench)))!;
      expect(sets, hasLength(2));
      final workout = await tester.runAsync(
        () => repositories.workoutSessions.getById(bench.workoutId),
      );
      expect(workout!.endedAt, isNotNull);
      // The rest the Set started ran before Finish, which stopped it.
      final restId = scheduler.schedules.single.timerId;
      final timer = await tester.runAsync(
        () => repositories.restTimers.getById(restId),
      );
      expect(timer!.status, RestTimerStatus.canceled);
      expect(scheduler.cancels, contains(restId));

      await _closeFinishSummary(
        tester,
        until: () => trainingScreens() == 0,
      );
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen(
        'Log set on a Workout that ended after the screen opened starts no '
        'rest', (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;

      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        timerBackgroundScheduler: scheduler,
      );
      await _waitForFinder(tester, finishButton);

      // The Workout ends elsewhere (auto-finish, an agent, sync) after the
      // screen loaded it: the screen still holds it open.
      await tester.runAsync(() async {
        final workout =
            await repositories.workoutSessions.getById(bench.workoutId);
        await repositories.workoutSessions.updateEndedAt(
          bench.workoutId,
          endedAt: workout!.startedAt.add(const Duration(hours: 1)),
        );
      });
      await _settle(tester);

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      for (var round = 0; round < 10; round += 1) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, bench)))!;
      expect(sets, hasLength(2));
      expect(scheduler.schedules, isEmpty);
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
        ),
        isNull,
      );
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen('Log set tapped while Finish Workout runs is ignored',
        (tester) async {
      final scheduler = _RecordingTimerBackgroundScheduler(
        TimerBackgroundPermissionStatus.granted,
      );
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          rest: const Duration(seconds: 90),
          performedCount: 1,
        ),
      ))!;

      await _pumpFinishHost(
        tester,
        repositories,
        bench,
        timerBackgroundScheduler: scheduler,
      );
      await _waitForFinder(tester, finishButton);
      // Values Log set would log, were the tap not ignored.
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '8',
      );

      await tester.tap(finishButton);
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _waitForFinder(tester, find.byKey(FinishSummarySheet.sheetKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, bench)))!;
      expect(sets, hasLength(1));
      expect(scheduler.schedules, isEmpty);
      expect(
        await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
        ),
        isNull,
      );

      await _closeFinishSummary(
        tester,
        until: () => trainingScreens() == 0,
      );
      await _disposeFinishHost(tester);
    });

    _testTrainingScreen('Finish Workout keeps its text at textScaler 2.0',
        (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '8')],
          performedCount: 1,
        ),
      ))!;

      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
        textScaler: const TextScaler.linear(2.0),
        surfaceSize: const Size(412, 915),
      );
      await _waitForFinder(tester, finishButton);
      await _settle(tester);

      expect(tester.takeException(), isNull);
      final text = find.descendant(
        of: finishButton,
        matching: find.text('Finish Workout'),
      );
      expect(text, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      expect(paragraph.didExceedMaxLines, isFalse);
      // It may wrap to two lines on a narrow phone, but every line shows,
      // inside the button.
      final textRect = tester.getRect(text);
      final buttonRect = tester.getRect(finishButton);
      expect(buttonRect.contains(textRect.topLeft), isTrue);
      expect(
        buttonRect.contains(textRect.bottomRight - const Offset(1, 1)),
        isTrue,
      );
      final screen = Offset.zero & tester.view.physicalSize;
      expect(screen.contains(tester.getRect(finishButton).bottomRight), isTrue);
      _expectMinimumTargetSize(tester, finishButton);
    });
  });

  group('kill and reopen', () {
    _testTrainingScreen(
        'CUJ 14: after a kill, Set 3 is current and the rest resumes', (
      tester,
    ) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('perennia_cuj14_'),
      ))!;
      final file = File('${directory.path}/perennia.sqlite');
      AppDatabase? database = AppDatabase.openFile(file);
      try {
        var repositories = TrainingRepositories(database);
        final bench = (await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            name: 'Bench Press',
            planned: List<LoggedSet>.filled(
              3,
              _loadRepsValues(load: '60', reps: '10'),
            ),
            rest: const Duration(seconds: 90),
            performedCount: 1,
          ),
        ))!;
        final row = (await tester.runAsync(
          () => _createPlannedExercise(
            repositories,
            workoutId: bench.workoutId,
            name: 'Barbell Row',
            planned: List<LoggedSet>.filled(
              3,
              _loadRepsValues(load: '50', reps: '10'),
            ),
            performedCount: 2,
          ),
        ))!;
        await tester.runAsync(
          () => repositories.exerciseGroups.create(
            ExerciseGroupDraft(
              workoutId: bench.workoutId,
              name: 'A1 superset',
              colorHex: '#2F6FED',
              workoutExerciseIds: <String>[
                bench.workoutExerciseId,
                row.workoutExerciseId,
              ],
            ),
          ),
        );

        await _pumpTrainingScreen(
          tester,
          repositories,
          bench.workoutExerciseId,
          liveSets: true,
        );
        await _settle(tester);
        expect(_logSetLabel(tester), 'Log set 2 of 3');
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settle(tester);
        final timer = (await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
        ))!;
        expect(timer.sourceSetId, bench.setIds[1]);
        expect(timer.duration, const Duration(seconds: 90));

        // Kill: the tree goes and the database closes with the rest running.
        await _disposeWidgetTree(tester);
        await tester.runAsync(() => database!.close());
        database = null;

        // The app stays dead for 30 s, so the reopened strip has to count
        // from the stored deadline: a rest started again would show 1:30.
        await tester.pump(const Duration(seconds: 30));
        final reopenedAt = clock.now().toUtc();

        // Reopen the same file and rebuild the screen on Bench Press.
        database = AppDatabase.openFile(file);
        repositories = TrainingRepositories(database);
        await _pumpTrainingScreen(
          tester,
          repositories,
          bench.workoutExerciseId,
          liveSets: true,
        );
        await _settle(tester);

        expect(_rowLabel(tester, bench.setIds[0]), 'Set 1, done, 60 kg x 10');
        expect(_rowLabel(tester, bench.setIds[1]), 'Set 2, done, 60 kg x 10');
        expect(_rowLabel(tester, bench.setIds[2]), 'Set 3, next, 60 kg x 10');
        expect(_logSetLabel(tester), 'Log set 3 of 3');
        expect(
          _contextLine(tester),
          'A1 superset · Round 3 of 3 · Next: Barbell Row',
        );
        final resumed = (await tester.runAsync(
          () => repositories.restTimers.getCurrentForWorkout(bench.workoutId),
        ))!;
        expect(resumed.id, timer.id);
        expect(resumed.status, RestTimerStatus.running);
        expect(resumed.deadlineAt, timer.deadlineAt);
        await _waitForFinder(
          tester,
          find.byKey(TrainingScreen.restStripStopKey),
        );
        // Without its ticker the strip draws the rest at the moment it read
        // `clock` (the test's fake clock), somewhere between the reopen and
        // now, and rounds up as it does on a device. How much fake time that
        // is depends on how many frames the waits above pumped while the
        // database answered in real time, so the expected value is bounded
        // by those two moments, not by a fixed slack: a slack let a run whose
        // frames straddled a whole second fail.
        final maxShownSeconds = ceilToSeconds(
          resumed.deadlineAt.difference(reopenedAt),
        ).inSeconds;
        final minShownSeconds = ceilToSeconds(
          resumed.deadlineAt.difference(clock.now().toUtc()),
        ).inSeconds;
        expect(maxShownSeconds, lessThanOrEqualTo(60));
        expect(
          _restStripSeconds(tester),
          inInclusiveRange(minShownSeconds, maxShownSeconds),
        );
      } finally {
        await _disposeWidgetTree(tester);
        final open = database;
        await tester.runAsync(() async {
          await open?.close();
          await directory.delete(recursive: true);
        });
      }
    });
  });

  group('Exercise Memory', () {
    late AppDatabase database;
    late TrainingRepositories repositories;

    setUp(() {
      database = AppDatabase.inMemory();
      repositories = TrainingRepositories(database);
    });

    tearDown(() async {
      await database.close();
    });

    /// An earlier Workout, before every fixture Workout, in which
    /// [exerciseId] was performed as [values], in order.
    Future<String> performedEarlier(
      String exerciseId,
      List<LoggedSet> values,
    ) async {
      final workoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime.utc(2026, 10, 30, 6),
          timezone: 'UTC',
        ),
      );
      for (var index = 0; index < values.length; index += 1) {
        await repositories.sets.create(
          LoggedSetDraft(
            workoutId: workoutId,
            exerciseId: exerciseId,
            position: index,
            values: values[index],
            isCompleted: true,
          ),
        );
      }
      return workoutId;
    }

    bool loadFieldHasFocus(WidgetTester tester) {
      return tester
          .widget<TextField>(
            find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          )
          .focusNode!
          .hasFocus;
    }

    void expectEnterLoadNotice(WidgetTester tester) {
      // The strip's crossfade may still hold the previous Notice.
      final notice = find.byKey(TrainingScreen.enterLoadNoticeKey).last;
      expect(_inRestStrip(notice), findsOneWidget);
      expect(tester.widget<Text>(notice).data, 'Enter a load');
      expect(
        find.ancestor(
          of: notice,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.liveRegion == true,
          ),
        ),
        findsOneWidget,
      );
    }

    _testTrainingScreen(
        'CUJ 5: no load yet renders a dash, an empty load logs nothing, '
        'and the first load typed fills the later Sets', (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: List<LoggedSet>.filled(3, _repsValues('8')),
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      expect(
        find.descendant(
          of: find.byKey(TrainingScreen.setTileKey(plan.setIds[1])),
          matching: find.text('– kg x 8'),
        ),
        findsOneWidget,
      );
      expect(
        _rowLabel(tester, plan.setIds[0]),
        'Set 1, next, no load yet kg x 8',
      );
      expect(
        _fieldText(
          tester,
          TrainingScreen.dimensionFieldKey(DimensionId.load),
        ),
        isEmpty,
      );

      for (final entered in <String>['', '  ', '.']) {
        await tester.enterText(
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
          entered,
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
        await _settle(tester);

        final sets =
            (await tester.runAsync(() => _setsOf(repositories, plan)))!;
        expect(sets.any((set) => set.isCompleted), isFalse);
        expect(sets.every((set) => set.values.load == null), isTrue);
        expectEnterLoadNotice(tester);
        expect(loadFieldHasFocus(tester), isTrue);
      }

      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '60',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, false, false]);
      expect(
        sets.map((set) => set.values),
        List<LoggedSet>.filled(3, _loadRepsValues(load: '60', reps: '8')),
      );
      expect(
        find.text('Set 1 logged · 2 later sets updated'),
        findsOneWidget,
      );
    });

    _testTrainingScreen(
        'Update of a Performed Set with an empty load writes nothing',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[
            _loadRepsValues(load: '60', reps: '8'),
            _loadRepsValues(load: '60', reps: '8'),
          ],
          performedCount: 1,
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);
      await tester.tap(find.byKey(TrainingScreen.setTileKey(plan.setIds[0])));
      await tester.pump();
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        ' ',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.tap(find.byKey(TrainingScreen.updateSetButtonKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets[0].values, _loadRepsValues(load: '60', reps: '8'));
      expect(find.byKey(TrainingScreen.updateSetButtonKey), findsOneWidget);
      expectEnterLoadNotice(tester);
      expect(loadFieldHasFocus(tester), isTrue);
    });

    _testTrainingScreen(
        'an exercise with no Sets here shows its remembered values in '
        'their stored units, and Add set copies them', (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Deadlift',
          planned: const <LoggedSet>[],
        ),
      ))!;
      final pounds = LoggedSet.fromValues(const <SetDimensionValue>[
        SetDimensionValue(
          dimension: DimensionId.load,
          entered: '185',
          unit: TrainingUnit.pound,
        ),
        SetDimensionValue(
          dimension: DimensionId.reps,
          entered: '5',
          unit: TrainingUnit.repetition,
        ),
      ]);
      await tester.runAsync(
        () => performedEarlier(plan.exerciseId, <LoggedSet>[pounds]),
      );
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      final loadField =
          find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load));
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '185',
      );
      expect(
        find.descendant(of: loadField, matching: find.text('lb')),
        findsOneWidget,
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '5',
      );

      await tester.tap(find.byKey(TrainingScreen.addSetButtonKey));
      await _settle(tester);
      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.single.isCompleted, isFalse);
      expect(sets.single.values, pounds);
    });

    _testTrainingScreen(
        'the form prefers this visit\'s values, then memory with no Sets '
        'here, then the exercise\'s last Set here', (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '90', reps: '6')],
          performedCount: 1,
        ),
      ))!;
      await tester.runAsync(
        () => performedEarlier(
          plan.exerciseId,
          <LoggedSet>[_loadRepsValues(load: '100', reps: '5')],
        ),
      );
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      // Step 3: the exercise has a Set here, so its last Set wins over
      // the remembered 100 kg.
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '90',
      );
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.reps)),
        '6',
      );

      // Step 1: after a Set logged in this visit, the form keeps it.
      await tester.enterText(
        find.byKey(TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '95',
      );
      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);
      expect(
        _fieldText(tester, TrainingScreen.dimensionFieldKey(DimensionId.load)),
        '95',
      );
    });

    _testTrainingScreen(
        'Add round: a member with Sets copies its last Set; one with none '
        'takes its first remembered Set, with no rest', (tester) async {
      final bench = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[_loadRepsValues(load: '60', reps: '10')],
          performedCount: 1,
          rest: const Duration(seconds: 90),
        ),
      ))!;
      final row = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          workoutId: bench.workoutId,
          name: 'Cable Row',
          planned: const <LoggedSet>[],
        ),
      ))!;
      await tester.runAsync(
        () => performedEarlier(row.exerciseId, <LoggedSet>[
          _loadRepsValues(load: '40', reps: '12'),
          _loadRepsValues(load: '35', reps: '12'),
        ]),
      );
      await tester.runAsync(
        () => repositories.exerciseGroups.create(
          ExerciseGroupDraft(
            workoutId: bench.workoutId,
            name: 'Pair',
            colorHex: '#2F6FED',
            workoutExerciseIds: <String>[
              bench.workoutExerciseId,
              row.workoutExerciseId,
            ],
          ),
        ),
      );
      await _pumpTrainingScreen(
        tester,
        repositories,
        bench.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      await tester.tap(find.byKey(TrainingScreen.addRoundButtonKey));
      await _settle(tester);

      final benchSets =
          (await tester.runAsync(() => _setsOf(repositories, bench)))!;
      expect(benchSets, hasLength(2));
      expect(benchSets.last.isCompleted, isFalse);
      expect(benchSets.last.values, _loadRepsValues(load: '60', reps: '10'));
      expect(benchSets.last.plannedRestAfter, const Duration(seconds: 90));
      final rowSets =
          (await tester.runAsync(() => _setsOf(repositories, row)))!;
      expect(rowSets.single.isCompleted, isFalse);
      expect(rowSets.single.values, _loadRepsValues(load: '40', reps: '12'));
      expect(rowSets.single.plannedRestAfter, isNull);
    });

    _testTrainingScreen(
        'a remembered plan repeats in two taps with no later sets updated',
        (tester) async {
      final plan = (await tester.runAsync(
        () => _createPlannedExercise(
          repositories,
          name: 'Bench Press',
          planned: <LoggedSet>[
            _loadRepsValues(load: '80', reps: '8'),
            _loadRepsValues(load: '80', reps: '8'),
            _loadRepsValues(load: '75', reps: '8'),
          ],
        ),
      ))!;
      await _pumpTrainingScreen(
        tester,
        repositories,
        plan.workoutExerciseId,
        liveSets: true,
      );
      await _settle(tester);

      await tester.tap(find.byKey(TrainingScreen.logSetButtonKey));
      await _settle(tester);

      final sets = (await tester.runAsync(() => _setsOf(repositories, plan)))!;
      expect(sets.map((set) => set.isCompleted), <bool>[true, false, false]);
      expect(sets.map((set) => set.values), <LoggedSet>[
        _loadRepsValues(load: '80', reps: '8'),
        _loadRepsValues(load: '80', reps: '8'),
        _loadRepsValues(load: '75', reps: '8'),
      ]);
      expect(_inRestStrip(find.text('Set 1 logged')), findsOneWidget);
      expect(find.textContaining('later set'), findsNothing);
    });
  });
}

/// A widget test of the Training Screen that always tears the tree down
/// with [_disposeWidgetTree]: the screen holds live Drift streams for the
/// whole Workout, whose cancellation leaves timers the binding must run.
void _testTrainingScreen(
  String description,
  WidgetTesterCallback callback,
) {
  testWidgets(description, (tester) async {
    try {
      await callback(tester);
    } finally {
      await _disposeWidgetTree(tester);
    }
  });
}

Future<String> _createWorkoutExercise(
  TrainingRepositories repositories, {
  required String name,
  required ExerciseType type,
  bool isUnilateral = false,
  bool usesRpe = false,
}) async {
  final exerciseId = await repositories.exercises.create(
    ExerciseDraft(
      name: name,
      type: type,
      isUnilateral: isUnilateral,
      usesRpe: usesRpe,
    ),
  );
  final workoutId = await repositories.workoutSessions.create(
    WorkoutSessionDraft(
      startedAt: DateTime.utc(2026, 6, 14, 6),
      timezone: 'Australia/Brisbane',
    ),
  );
  return repositories.workoutExercises.create(
    WorkoutExerciseDraft(
      workoutId: workoutId,
      exerciseId: exerciseId,
    ),
  );
}

Future<String> _createWorkoutExerciseInWorkout(
  TrainingRepositories repositories, {
  required String workoutId,
  required String name,
  required ExerciseType type,
}) async {
  final exerciseId = await repositories.exercises.create(
    ExerciseDraft(
      name: name,
      type: type,
    ),
  );
  return repositories.workoutExercises.create(
    WorkoutExerciseDraft(
      workoutId: workoutId,
      exerciseId: exerciseId,
    ),
  );
}

Future<String> _createBenchSet(
  TrainingRepositories repositories, {
  required String workoutId,
  required String exerciseId,
  required int position,
  required String load,
  required String reps,
  bool isCompleted = false,
  String actor = 'app',
}) {
  return repositories.sets.create(
    LoggedSetDraft(
      workoutId: workoutId,
      exerciseId: exerciseId,
      position: position,
      values: _loadRepsValues(load: load, reps: reps),
      isCompleted: isCompleted,
    ),
    actor: actor,
  );
}

LoggedSet _loadRepsValues({
  required String load,
  required String reps,
}) {
  return LoggedSet.fromValues(
    <SetDimensionValue>[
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
    ],
  );
}

Future<void> _pumpTrainingScreen(
  WidgetTester tester,
  TrainingRepositories repositories,
  String workoutExerciseId, {
  Stream<List<LoggedSetRecord>>? setsStream,
  Stream<Set<String>>? recordSetIdsStream,
  bool useProductionRecordProvider = false,
  TimerCuePlayer? timerCuePlayer,
  TimerBackgroundScheduler? timerBackgroundScheduler,
  SettingsRepository? settingsRepository,
  ThemeData? theme,
  TextScaler? textScaler,
  bool disableAnimations = false,
  bool enableRestTimerTicker = false,
  bool liveSets = false,
  Size surfaceSize = const Size(800, 1600),
  ExerciseCatalogRepository? catalogRepository,
}) async {
  // A phone-tall surface, so the rows, the form and the pinned buttons are
  // all on screen without scrolling.
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final initialWorkoutExercise = await tester.runAsync(
    () => repositories.workoutExercises.getById(workoutExerciseId),
  );
  final initialExercise = await tester.runAsync(
    () => repositories.exercises.getById(initialWorkoutExercise!.exerciseId),
  );
  final initialFirstSetValues = await tester.runAsync(
    () => repositories.sets.resolveFirstSetValues(
      initialWorkoutExercise!.workoutId,
      initialWorkoutExercise.exerciseId,
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => repositories.database),
        trainingRepositoriesProvider.overrideWith((ref) => repositories),
        if (settingsRepository != null)
          settingsRepositoryProvider.overrideWith((ref) => settingsRepository),
        if (catalogRepository != null)
          exerciseCatalogRepositoryProvider.overrideWith(
            (ref) => catalogRepository,
          ),
        if (timerCuePlayer != null)
          timerCuePlayerProvider.overrideWith((ref) => timerCuePlayer),
        if (timerBackgroundScheduler != null)
          timerBackgroundSchedulerProvider.overrideWith(
            (ref) => timerBackgroundScheduler,
          ),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) {
          final scaler = textScaler;
          if ((scaler == null && !disableAnimations) || child == null) {
            return child ?? const SizedBox.shrink();
          }
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: scaler ?? media.textScaler,
              disableAnimations: disableAnimations,
            ),
            child: child,
          );
        },
        home: TrainingScreen(
          workoutExerciseId: workoutExerciseId,
          initialWorkoutExercise: initialWorkoutExercise,
          initialExercise: initialExercise,
          initialFirstSetValues: initialFirstSetValues,
          setsStream: liveSets
              ? null
              : setsStream ??
                  Stream<List<LoggedSetRecord>>.value(
                    const <LoggedSetRecord>[],
                  ),
          recordSetIdsStream: useProductionRecordProvider
              ? recordSetIdsStream
              : recordSetIdsStream ??
                  Stream<Set<String>>.value(const <String>{}),
          enableRestTimerTicker: enableRestTimerTicker,
        ),
      ),
    ),
  );
  await _waitForFinder(
    tester,
    find.byWidgetPredicate(
      (widget) =>
          widget.key == TrainingScreen.logSetButtonKey ||
          widget.key == TrainingScreen.updateSetButtonKey,
    ),
  );
}

const _openerText = 'Opener';
const _workoutStandIn = 'Workout screen stand-in';
const _otherScreenText = 'Another screen';

/// A route [_pumpFinishHost] stacks above the opener.
enum _FinishHostRoute {
  /// A stand-in named as the Workout screen's, so the test reads only what
  /// the Training Screen does.
  workoutScreen,

  /// A screen that is not the Workout's, such as a Library screen.
  other,

  /// The exercise's page, as the app pushes it.
  exercisePage,
}

/// The Training Screen as the app reaches it: an opener, then [stack] above
/// it, by default the Workout screen and the exercise's page (a rest
/// notification's tap pushes the page over whatever is on top instead).
Future<void> _pumpFinishHost(
  WidgetTester tester,
  TrainingRepositories repositories,
  _PlanFixture plan, {
  List<_FinishHostRoute> stack = const <_FinishHostRoute>[
    _FinishHostRoute.workoutScreen,
    _FinishHostRoute.exercisePage,
  ],
  TimerBackgroundScheduler? timerBackgroundScheduler,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => repositories.database),
        trainingRepositoriesProvider.overrideWith((ref) => repositories),
        // Skips the real New Bests read, which runs `compute`.
        progressFeatureRepositoryProvider.overrideWith(
          (ref) => const StubProgressFeatureRepository(),
        ),
        if (timerBackgroundScheduler != null)
          timerBackgroundSchedulerProvider.overrideWith(
            (ref) => timerBackgroundScheduler,
          ),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text(_openerText)),
      ),
    ),
  );
  for (final route in stack) {
    unawaited(
      navigatorKey.currentState!.push(
        switch (route) {
          _FinishHostRoute.workoutScreen => MaterialPageRoute<void>(
              settings:
                  RouteSettings(name: workoutScreenRouteName(plan.workoutId)),
              builder: (_) => const Scaffold(body: Text(_workoutStandIn)),
            ),
          _FinishHostRoute.other => MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/library'),
              builder: (_) => const Scaffold(body: Text(_otherScreenText)),
            ),
          _FinishHostRoute.exercisePage =>
            buildExercisePageRoute(plan.workoutExerciseId),
        },
      ),
    );
  }
  await _waitForFinder(tester, find.byKey(TrainingScreen.logSetButtonKey));
  // Past the page transitions, so only the top route is onstage.
  await tester.pump(const Duration(milliseconds: 500));
  await _settle(tester);
}

/// Taps the open Finish summary's Done, then pumps until [until] holds (the
/// screens Finish Workout leaves are gone), and lets the reads the closed
/// screens started finish.
Future<void> _closeFinishSummary(
  WidgetTester tester, {
  required bool Function() until,
}) async {
  // Past the sheet's entrance, so Done is on screen.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.byKey(FinishSummarySheet.doneKey));
  for (var attempt = 0; attempt < 50 && !until(); attempt += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await _settle(tester);
}

/// The Finish summary's reads run on the real clock; let them end before the
/// database closes, as the Finish summary tests do.
Future<void> _disposeFinishHost(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var round = 0; round < 20; round += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Resolves the rest strip's `State`, which owns the ticker. Its key sits
/// on the strip's root box, so walk up to the enclosing [RestStrip].
State _restStripState(WidgetTester tester) {
  return tester.state(
    find.ancestor(
      of: find.byKey(TrainingScreen.restStripKey),
      matching: find.byType(RestStrip),
    ),
  );
}

/// The strip's visible remaining time ("Rest 1:12") in seconds. The strip
/// counts down on the real clock, so callers allow for a few seconds.
int _restStripSeconds(WidgetTester tester) {
  final text = tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(TrainingScreen.restStripKey),
          matching: find.textContaining(RegExp(r'^Rest \d')),
        ),
      )
      .data!;
  final match = RegExp(r'^Rest (\d+):(\d\d)$').firstMatch(text);
  if (match == null) {
    fail('The rest strip reads "$text".');
  }
  return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
}

void _expectMinimumTargetSize(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48));
  expect(size.height, greaterThanOrEqualTo(48));
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 10; i += 1) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _waitForFinder(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 50; attempt += 1) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }

  fail('Timed out waiting for $finder.');
}

/// Waits for [finder] while repository writes run in real time.
///
/// [_waitForFinder] only advances the fake clock, so it never lets a Drift
/// write that is still in flight finish. A single [_settleRepositoryWork]
/// gives that write 10 ms of real time, which a busy machine can overrun.
/// This alternates the two until [finder] matches.
Future<void> _waitForFinderAfterRepositoryWork(
  WidgetTester tester,
  Finder finder,
) async {
  for (var attempt = 0; attempt < 100; attempt += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }

  fail('Timed out waiting for $finder.');
}

Future<void> _waitForCondition(
  bool Function() condition, {
  int attempts = 50,
}) async {
  for (var attempt = 0; attempt < attempts; attempt += 1) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (condition()) {
      return;
    }
  }

  fail('Timed out waiting for condition.');
}

String _fieldText(WidgetTester tester, Key key) {
  final field = tester.widget<TextField>(find.byKey(key));
  return field.controller?.text ?? '';
}

Future<void> _settleRepositoryWork(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 10)),
  );
  await tester.pump();
}

Duration _s(int seconds) => Duration(seconds: seconds);

/// Advances the test's clock to the moment [remaining] before [deadline], and
/// draws the frame for it. Negative [remaining] is past the deadline.
Future<void> _pumpToRemaining(
  WidgetTester tester,
  DateTime deadline,
  Duration remaining,
) async {
  final delta = deadline.subtract(remaining).difference(clock.now());
  expect(delta.isNegative, isFalse, reason: 'The clock is already past that.');
  await tester.pump(delta);
  await tester.pump();
}

/// Waits for the strip to finish writing an end. Reading the row before that
/// would wait forever: `tester.runAsync` pumps nothing, so the write's open
/// transaction would never finish.
Future<void> _waitForCancels(
  WidgetTester tester,
  _RecordingTimerBackgroundScheduler scheduler,
  int count,
) async {
  for (var attempt = 0; attempt < 50; attempt += 1) {
    await _settleRepositoryWork(tester);
    if (scheduler.cancels.length >= count) {
      await _settleRepositoryWork(tester);
      return;
    }
  }
  fail('Timed out waiting for $count cancels.');
}

/// Waits for Log set's work to reach its background schedule, which needs a
/// pump between each of its database reads.
Future<void> _waitForSchedules(
  WidgetTester tester,
  _RecordingTimerBackgroundScheduler scheduler,
  int count,
) async {
  for (var attempt = 0; attempt < 50; attempt += 1) {
    await _settleRepositoryWork(tester);
    if (scheduler.schedules.length >= count) {
      return;
    }
  }
  fail('Timed out waiting for $count schedules.');
}

Future<void> _pumpDrawerAnimation(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _disposeWidgetTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _pumpFrames(tester);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 10)),
  );
  await _pumpFrames(tester);
}

class _RecordingTimerCuePlayer implements TimerCuePlayer {
  final played = <TimerCue>[];
  final volumes = <double>[];
  var prepares = 0;

  @override
  Future<void> prepare() async {
    prepares += 1;
  }

  @override
  Future<void> play(TimerCue cue, {required double volume}) async {
    played.add(cue);
    volumes.add(volume);
  }
}

/// Once armed, holds the first read of the rest timer that follows a rest
/// timer insert (the Training Screen reading back the timer it started)
/// until [release].
class _RestTimerReadGate extends QueryInterceptor {
  var _armed = false;
  var _inserted = false;
  final _released = Completer<void>();
  var holding = false;

  void arm() => _armed = true;

  void release() {
    if (!_released.isCompleted) {
      _released.complete();
    }
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (_armed && statement.contains(AppDatabase.restTimersTable)) {
      _inserted = true;
    }
    return super.runInsert(executor, statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (_inserted && statement.contains(AppDatabase.restTimersTable)) {
      _inserted = false;
      _armed = false;
      holding = true;
      await _released.future;
      holding = false;
    }
    return super.runSelect(executor, statement, args);
  }
}

class _RecordingTimerBackgroundScheduler implements TimerBackgroundScheduler {
  _RecordingTimerBackgroundScheduler(this.status);

  final TimerBackgroundPermissionStatus status;
  final schedules = <TimerBackgroundSchedule>[];
  final cancels = <String>[];
  final inAppTimerCues = <bool>[];

  /// Schedules and cancels together, in the order native receives them.
  final scheduleCalls = <String>[];

  /// Cancels and in-app cue values together, in the order native receives them.
  final cueCalls = <String>[];

  @override
  Future<TimerBackgroundPermissionStatus> requestPermissionIfNeeded() async {
    return status;
  }

  @override
  Future<TimerBackgroundPermissionStatus> notificationPermissionStatus() async {
    return status;
  }

  @override
  Future<TimerBackgroundPermissionStatus> schedule(
    TimerBackgroundSchedule schedule,
  ) async {
    schedules.add(schedule);
    scheduleCalls.add('schedule:${schedule.timerId}');
    return status;
  }

  @override
  Future<void> cancel(String timerId) async {
    cancels.add(timerId);
    scheduleCalls.add('cancel:$timerId');
    cueCalls.add('cancel:$timerId');
  }

  @override
  Future<void> setInAppTimerCues(bool active) async {
    inAppTimerCues.add(active);
    cueCalls.add('inAppCues:$active');
  }
}

/// Holds the first schedule's result until the test completes [firstResult].
class _HoldFirstScheduleScheduler extends _RecordingTimerBackgroundScheduler {
  _HoldFirstScheduleScheduler(super.status);

  final firstResult = Completer<TimerBackgroundPermissionStatus>();

  @override
  Future<TimerBackgroundPermissionStatus> schedule(
    TimerBackgroundSchedule schedule,
  ) {
    final isFirst = schedules.isEmpty;
    schedules.add(schedule);
    return isFirst ? firstResult.future : Future.value(status);
  }
}

Future<void> _emitSets(
  WidgetTester tester,
  TrainingRepositories repositories,
  String workoutId,
  StreamController<List<LoggedSetRecord>> controller,
) async {
  final sets = await tester.runAsync(
    () => repositories.sets.listActiveForWorkout(workoutId),
  );
  controller.add(sets ?? const <LoggedSetRecord>[]);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

Future<void> _emitRecordSetIds(
  WidgetTester tester,
  TrainingRepositories repositories,
  String exerciseId,
  StreamController<Set<String>> controller,
) async {
  final result = await tester.runAsync(
    () => ExerciseAnalyticsRepository(
      repositories.database,
    ).getForExercise(exerciseId),
  );
  controller.add(
    result?.headlineRecords.map((record) => record.setId).toSet() ??
        const <String>{},
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

class _PlanFixture {
  const _PlanFixture({
    required this.workoutId,
    required this.exerciseId,
    required this.workoutExerciseId,
    required this.setIds,
  });

  final String workoutId;
  final String exerciseId;
  final String workoutExerciseId;

  /// The Sets in plan order.
  final List<String> setIds;
}

/// An exercise in a Workout with [planned] Sets, the first
/// [performedCount] of them already performed, each with [rest].
Future<_PlanFixture> _createPlannedExercise(
  TrainingRepositories repositories, {
  String? workoutId,
  required String name,
  ExerciseType? type,
  required List<LoggedSet> planned,
  Duration? rest,
  int performedCount = 0,
  DateTime? endedAt,
}) async {
  final resolvedWorkoutId = workoutId ??
      await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime.utc(2026, 11, 2, 6),
          timezone: 'UTC',
          endedAt: endedAt,
        ),
      );
  final exerciseId = await repositories.exercises.create(
    ExerciseDraft(
      name: name,
      type: type ??
          ExerciseType(
            const <DimensionId>[DimensionId.load, DimensionId.reps],
          ),
    ),
  );
  final workoutExerciseId = await repositories.workoutExercises.create(
    WorkoutExerciseDraft(workoutId: resolvedWorkoutId, exerciseId: exerciseId),
  );
  final setIds = <String>[];
  for (var index = 0; index < planned.length; index += 1) {
    final position =
        await repositories.sets.nextPositionForWorkout(resolvedWorkoutId);
    setIds.add(
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: resolvedWorkoutId,
          exerciseId: exerciseId,
          position: position,
          values: planned[index],
          plannedRestAfter: rest,
          isCompleted: index < performedCount,
        ),
      ),
    );
  }
  return _PlanFixture(
    workoutId: resolvedWorkoutId,
    exerciseId: exerciseId,
    workoutExerciseId: workoutExerciseId,
    setIds: setIds,
  );
}

/// CUJ 13: the superset [Pull-Up, Incline Press], each with one performed
/// and two planned Sets, and Incline Machine Press last performed at
/// 40 kg x 10 in an earlier Workout. The catalogue offers both exercises
/// the tests pick.
Future<_ReplaceFixture> _createReplaceFixture(
  TrainingRepositories repositories,
) async {
  final pullUp = await _createPlannedExercise(
    repositories,
    name: 'Pull-Up',
    type: ExerciseType(const <DimensionId>[DimensionId.reps]),
    planned: List<LoggedSet>.filled(3, _repsValues('8')),
    rest: const Duration(seconds: 60),
    performedCount: 1,
  );
  final incline = await _createPlannedExercise(
    repositories,
    workoutId: pullUp.workoutId,
    name: 'Incline Press',
    planned: List<LoggedSet>.filled(
      3,
      _loadRepsValues(load: '26', reps: '10'),
    ),
    rest: const Duration(seconds: 90),
    performedCount: 1,
  );
  await repositories.exerciseGroups.create(
    ExerciseGroupDraft(
      workoutId: pullUp.workoutId,
      name: 'Superset',
      colorHex: '#2F6FED',
      workoutExerciseIds: <String>[
        pullUp.workoutExerciseId,
        incline.workoutExerciseId,
      ],
    ),
  );
  // An earlier Workout, so its Set is the machine's last performed one.
  final earlierWorkoutId = await repositories.workoutSessions.create(
    WorkoutSessionDraft(
      startedAt: DateTime.utc(2026, 10, 30, 6),
      timezone: 'UTC',
    ),
  );
  final earlier = await _createPlannedExercise(
    repositories,
    workoutId: earlierWorkoutId,
    name: 'Incline Machine Press',
    planned: <LoggedSet>[_loadRepsValues(load: '40', reps: '10')],
    performedCount: 1,
  );
  final machinePress =
      (await repositories.exercises.getById(earlier.exerciseId))!;
  final pullUpExercise =
      (await repositories.exercises.getById(pullUp.exerciseId))!;
  return _ReplaceFixture(
    pullUp: pullUp,
    incline: incline,
    machinePress: machinePress,
    pullUpExercise: pullUpExercise,
    catalog: _strengthCatalog(<ExerciseRecord>[machinePress, pullUpExercise]),
  );
}

/// Incline Press alone, with two Planned Sets and none performed, and
/// Incline Machine Press last performed at 40 kg x 10 in an earlier
/// Workout.
Future<
    ({
      _PlanFixture incline,
      ExerciseRecord machinePress,
      ExerciseCatalogRepository catalog,
    })> _createUngroupedReplaceFixture(
  TrainingRepositories repositories,
) async {
  final incline = await _createPlannedExercise(
    repositories,
    name: 'Incline Press',
    planned: List<LoggedSet>.filled(
      2,
      _loadRepsValues(load: '26', reps: '10'),
    ),
    rest: const Duration(seconds: 90),
  );
  final earlierWorkoutId = await repositories.workoutSessions.create(
    WorkoutSessionDraft(
      startedAt: DateTime.utc(2026, 10, 30, 6),
      timezone: 'UTC',
    ),
  );
  final earlier = await _createPlannedExercise(
    repositories,
    workoutId: earlierWorkoutId,
    name: 'Incline Machine Press',
    planned: <LoggedSet>[_loadRepsValues(load: '40', reps: '10')],
    performedCount: 1,
  );
  final machinePress =
      (await repositories.exercises.getById(earlier.exerciseId))!;
  return (
    incline: incline,
    machinePress: machinePress,
    catalog: _strengthCatalog(<ExerciseRecord>[machinePress]),
  );
}

ExerciseCatalogRepository _strengthCatalog(List<ExerciseRecord> exercises) {
  return StubExerciseCatalogRepository(
    sections: <ExerciseCatalogSectionRecord>[
      ExerciseCatalogSectionRecord(
        category: ExerciseCategoryRecord(
          id: 'category-strength',
          name: 'Strength',
          sortOrder: 0,
          colorHex: '#2F6FED',
          updatedAt: DateTime.utc(2026),
        ),
        exercises: exercises,
      ),
    ],
  );
}

class _ReplaceFixture {
  const _ReplaceFixture({
    required this.pullUp,
    required this.incline,
    required this.machinePress,
    required this.pullUpExercise,
    required this.catalog,
  });

  final _PlanFixture pullUp;
  final _PlanFixture incline;
  final ExerciseRecord machinePress;
  final ExerciseRecord pullUpExercise;
  final ExerciseCatalogRepository catalog;
}

/// Chooses Replace exercise in the app-bar menu and picks [exerciseId].
Future<void> _chooseReplace(WidgetTester tester, String exerciseId) async {
  await tester.tap(find.byKey(TrainingScreen.screenMenuButtonKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.byKey(TrainingScreen.replaceExerciseMenuItemKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  final pick = find.byKey(ExerciseCatalogPicker.selectButtonKey(exerciseId));
  await _waitForFinder(tester, pick);
  await tester.tap(pick);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// The Workout's rows Replace would write, with the times they were last
/// written, to show a refused Replace wrote nothing.
Future<List<String>> _workoutSnapshot(
  TrainingRepositories repositories,
  String workoutId,
) async {
  final workoutExercises =
      await repositories.workoutExercises.listActiveForWorkout(workoutId);
  final groups = await repositories.exerciseGroups.listActiveForWorkout(
    workoutId,
  );
  final sets = await repositories.sets.listActiveForWorkout(workoutId);
  return <String>[
    for (final row in workoutExercises)
      'exercise ${row.id} ${row.position} ${row.updatedAt}',
    for (final group in groups) ...<String>[
      'group ${group.id} ${group.updatedAt}',
      for (final member in group.members)
        'member ${member.id} ${member.workoutExerciseId} ${member.updatedAt}',
    ],
    for (final set in sets) 'set ${set.id} ${set.updatedAt}',
  ];
}

Future<List<String>> _exerciseNamesInOrder(
  TrainingRepositories repositories,
  String workoutId,
) async {
  final rows = await repositories.workoutExercises.listActiveForWorkout(
    workoutId,
  );
  return <String>[
    for (final row in rows)
      (await repositories.exercises.getById(row.exerciseId))!.name,
  ];
}

Future<List<LoggedSetRecord>> _setsOf(
  TrainingRepositories repositories,
  _PlanFixture plan,
) async {
  final sets = await repositories.sets.listActiveForWorkout(plan.workoutId);
  return sets.where((set) => set.exerciseId == plan.exerciseId).toList()
    ..sort((a, b) {
      final byPosition = a.position.compareTo(b.position);
      return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
    });
}

LoggedSet _repsValues(String reps) {
  return LoggedSet.fromValues(<SetDimensionValue>[
    SetDimensionValue(
      dimension: DimensionId.reps,
      entered: reps,
      unit: TrainingUnit.repetition,
    ),
  ]);
}

/// A Set row's semantics label ("Set 1, next, 60 kg x 10").
String _rowLabel(WidgetTester tester, String setId) {
  final labels = tester
      .widgetList<Semantics>(
        find.descendant(
          of: find.byKey(TrainingScreen.setTileKey(setId)),
          matching: find.byType(Semantics),
        ),
      )
      .map((semantics) => semantics.properties.label)
      .whereType<String>();
  return labels.firstWhere((label) => label.startsWith('Set '));
}

bool _rowIsHighlighted(WidgetTester tester, String setId) {
  return tester
      .widget<ListTile>(
        find.descendant(
          of: find.byKey(TrainingScreen.setTileKey(setId)),
          matching: find.byType(ListTile),
        ),
      )
      .selected;
}

String _logSetLabel(WidgetTester tester) {
  return tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(TrainingScreen.logSetButtonKey),
          matching: find.byType(Text),
        ),
      )
      .data!;
}

String _restText(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(TrainingScreen.restAfterValueKey))
      .data!;
}

String? _contextLine(WidgetTester tester) {
  final finder = find.byKey(TrainingScreen.contextLineKey);
  return finder.evaluate().isEmpty ? null : tester.widget<Text>(finder).data;
}

Future<void> _waitForContextLine(WidgetTester tester, String expected) async {
  for (var attempt = 0; attempt < 50; attempt += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (_contextLine(tester) == expected) {
      return;
    }
  }
  fail('Timed out waiting for the context line "$expected"; it reads '
      '"${_contextLine(tester)}".');
}

/// Lets a tap's repository writes, and the Drift streams they wake, finish.
Future<void> _settle(WidgetTester tester) async {
  for (var round = 0; round < 6; round += 1) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// How long a confirmation with Undo shows on the status row.
const _confirmationDuration = Duration(seconds: 4);

/// Past the strip's 150 ms crossfade, whose outgoing child stays mounted.
const _crossfade = Duration(milliseconds: 200);

/// Past the strip's grace after a message with Undo ends, while what came in
/// ignores taps.
const _undoEndedGrace = Duration(milliseconds: 350);

/// The strip's remaining time, "Rest m:ss".
final _restCountdown = RegExp(r'^Rest \d+:\d\d$');

Finder _inRestStrip(Finder finder) {
  return find.descendant(
    of: find.byKey(TrainingScreen.restStripKey),
    matching: finder,
  );
}

Finder get _undoInRestStrip {
  return _inRestStrip(find.widgetWithText(TextButton, 'Undo'));
}

/// Taps the confirmation's Undo on the status row.
Future<void> _tapUndo(WidgetTester tester) async {
  await tester.tap(_undoInRestStrip);
}
