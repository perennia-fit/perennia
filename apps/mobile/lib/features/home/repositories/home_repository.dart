import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/training_repositories.dart';
import '../../../domain/training/plan_logging.dart'
    show ProgressExercise, progressExerciseFor;
import '../../../domain/training/training_day.dart';
import '../../../domain/training/training_dimensions.dart';

final homeRepositoryProvider = Provider<HomeRepository>(
  (ref) => RepositoryHomeRepository(ref.watch(trainingRepositoriesProvider)),
);

abstract interface class HomeRepository {
  Stream<HomeSummary> watchTrainingDay(TrainingDayDate localDate);

  Stream<HomeWorkoutSummary?> watchWorkout(String workoutId);

  /// Starts an empty Workout on [localDate], performed under [focusId] when
  /// the user chose a Focus to start from.
  Future<String> startNewWorkout(TrainingDayDate localDate, {String? focusId});

  Future<String> addExerciseToWorkout({
    required String workoutId,
    required String exerciseId,
  });

  Future<void> removeExerciseFromWorkout({
    required String workoutExerciseId,
  });

  Future<void> reorderWorkoutExercises({
    required String workoutId,
    required List<String> orderedWorkoutExerciseIds,
  });

  Future<void> linkWorkoutExercisesAsSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  });

  Future<void> unlinkWorkoutExercisesFromSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  });

  Future<void> updateWorkoutComment({
    required String workoutId,
    String? comment,
  });

  Future<void> updateWorkoutStartedAt({
    required String workoutId,
    required DateTime startedAt,
    required TrainingDayDate localDate,
  });

  Future<void> updateWorkoutEndedAt({
    required String workoutId,
    required DateTime endedAt,
  });

  /// Ends [workoutId] now and ends its running rest, if it has one: cancelled
  /// while it still counts down, marked expired once its deadline has
  /// passed. Returns that rest's id, so the caller can cancel its background
  /// notifications too; null when no rest was running.
  Future<String?> finishWorkout(String workoutId);

  Future<void> resumeWorkout(String workoutId);

  /// Deletes [workoutId], which cancels its rests. Returns the id of the rest
  /// still marked running, even past its deadline, so the caller can cancel
  /// its background notifications too; null when none was.
  Future<String?> deleteWorkout(String workoutId);

  Future<String> copyWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  });

  Future<void> moveWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  });

  Future<String> shareWorkout(String workoutId);
}

class StubHomeRepository implements HomeRepository {
  StubHomeRepository({
    HomeSummary? summary,
  }) : summary = summary ??
            HomeSummary(
              title: 'Training Day',
              selectedDate: const TrainingDayDate(year: 1970, month: 1, day: 1),
              status: 'No workout started',
            );

  final HomeSummary summary;

  @override
  Stream<HomeSummary> watchTrainingDay(TrainingDayDate localDate) {
    return Stream<HomeSummary>.value(summary);
  }

  @override
  Stream<HomeWorkoutSummary?> watchWorkout(String workoutId) {
    return Stream<HomeWorkoutSummary?>.value(null);
  }

  @override
  Future<String> startNewWorkout(
    TrainingDayDate localDate, {
    String? focusId,
  }) async {
    return 'stub-workout';
  }

  @override
  Future<String> addExerciseToWorkout({
    required String workoutId,
    required String exerciseId,
  }) async {
    return 'stub-workout-exercise';
  }

  @override
  Future<void> removeExerciseFromWorkout({
    required String workoutExerciseId,
  }) async {}

  @override
  Future<void> reorderWorkoutExercises({
    required String workoutId,
    required List<String> orderedWorkoutExerciseIds,
  }) async {}

  @override
  Future<void> linkWorkoutExercisesAsSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  }) async {}

  @override
  Future<void> unlinkWorkoutExercisesFromSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  }) async {}

  @override
  Future<void> updateWorkoutComment({
    required String workoutId,
    String? comment,
  }) async {}

  @override
  Future<void> updateWorkoutStartedAt({
    required String workoutId,
    required DateTime startedAt,
    required TrainingDayDate localDate,
  }) async {}

  @override
  Future<void> updateWorkoutEndedAt({
    required String workoutId,
    required DateTime endedAt,
  }) async {}

  @override
  Future<String?> finishWorkout(String workoutId) async => null;

  @override
  Future<void> resumeWorkout(String workoutId) async {}

  @override
  Future<String?> deleteWorkout(String workoutId) async => null;

  @override
  Future<String> copyWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  }) async {
    return 'stub-workout-copy';
  }

  @override
  Future<void> moveWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  }) async {}

  @override
  Future<String> shareWorkout(String workoutId) async {
    return 'Workout summary';
  }
}

class RepositoryHomeRepository implements HomeRepository {
  RepositoryHomeRepository(
    this._repositories, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final TrainingRepositories _repositories;
  final DateTime Function() _now;

  @override
  Stream<HomeSummary> watchTrainingDay(TrainingDayDate localDate) async* {
    await _repositories.catalog.ensurePlatformLibrarySeeded(actor: 'app');
    yield* _watchSummary(localDate);
  }

  @override
  Stream<HomeWorkoutSummary?> watchWorkout(String workoutId) async* {
    await _repositories.catalog.ensurePlatformLibrarySeeded(actor: 'app');
    yield* _watchWorkout(workoutId);
  }

  @override
  Future<String> startNewWorkout(
    TrainingDayDate localDate, {
    String? focusId,
  }) {
    final now = _now().toLocal();
    return _repositories.workoutSessions.create(
      WorkoutSessionDraft(
        startedAt: localDate.atLocalTimeOf(now),
        timezone: now.timeZoneName,
        localDate: localDate,
        focusId: focusId,
      ),
    );
  }

  @override
  Future<String> addExerciseToWorkout({
    required String workoutId,
    required String exerciseId,
  }) {
    return _repositories.workoutExercises.create(
      WorkoutExerciseDraft(
        workoutId: workoutId,
        exerciseId: exerciseId,
      ),
    );
  }

  @override
  Future<void> removeExerciseFromWorkout({
    required String workoutExerciseId,
  }) {
    return _repositories.workoutExercises.softDelete(workoutExerciseId);
  }

  @override
  Future<void> reorderWorkoutExercises({
    required String workoutId,
    required List<String> orderedWorkoutExerciseIds,
  }) {
    return _repositories.workoutExercises.reorderForWorkout(
      workoutId: workoutId,
      orderedIds: orderedWorkoutExerciseIds,
    );
  }

  @override
  Future<void> linkWorkoutExercisesAsSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  }) {
    return _repositories.exerciseGroups.linkAdjacent(
      workoutId: workoutId,
      firstWorkoutExerciseId: firstWorkoutExerciseId,
      secondWorkoutExerciseId: secondWorkoutExerciseId,
    );
  }

  @override
  Future<void> unlinkWorkoutExercisesFromSuperset({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  }) {
    return _repositories.exerciseGroups.unlinkAdjacent(
      workoutId: workoutId,
      firstWorkoutExerciseId: firstWorkoutExerciseId,
      secondWorkoutExerciseId: secondWorkoutExerciseId,
    );
  }

  @override
  Future<void> updateWorkoutComment({
    required String workoutId,
    String? comment,
  }) {
    return _repositories.workoutSessions.updateComment(
      workoutId,
      comment: comment,
    );
  }

  @override
  Future<void> updateWorkoutStartedAt({
    required String workoutId,
    required DateTime startedAt,
    required TrainingDayDate localDate,
  }) {
    return _repositories.workoutSessions.updateStartedAt(
      workoutId,
      startedAt: startedAt,
      localDate: localDate,
    );
  }

  @override
  Future<void> updateWorkoutEndedAt({
    required String workoutId,
    required DateTime endedAt,
  }) {
    return _repositories.workoutSessions.updateEndedAt(
      workoutId,
      endedAt: endedAt,
    );
  }

  /// Finish also ends the Workout's running rest. A rest left running after
  /// Finish keeps its row live and its background schedule queued, so its
  /// notification fires after the user has left the Workout (and often the
  /// app).
  ///
  /// A rest still counting down is cancelled. A row can also say running
  /// after its deadline: only a visible rest strip marks the end, so a rest
  /// that ran out while the app was in the background keeps its running
  /// status. That rest finished, so it is marked expired, as the strip would
  /// have marked it, rather than rewritten as cancelled. Either way the id is
  /// returned: the schedule cancel is what removes a delivered "Rest over"
  /// notification (and, on Android, stops the end tone), whose tap would
  /// otherwise open a Training Screen of the finished Workout. An expired or
  /// cancelled rest is left alone; its schedule was cancelled when it ended.
  ///
  /// All the writes share one batch: Finish is one user action, so the
  /// Activity Log shows it once and undoes the end and the rest's end
  /// together. Undoing it brings the rest's row back, not its background
  /// schedule, which lives outside the database: a revived rest is cued only
  /// by a visible rest strip. They also share one transaction: the app dying
  /// between the writes must not leave an ended Workout with its rest still
  /// running (and its "Get ready" notification still due).
  @override
  Future<String?> finishWorkout(String workoutId) {
    final now = _now().toUtc();
    final batchId = _repositories.uuidGenerator.generate();
    return _repositories.database.transaction(() async {
      await _repositories.workoutSessions.updateEndedAt(
        workoutId,
        endedAt: now,
        batchId: batchId,
      );
      final rest =
          await _repositories.restTimers.getCurrentForWorkout(workoutId);
      if (rest == null || rest.status != RestTimerStatus.running) {
        return null;
      }
      if (rest.isExpiredAt(now)) {
        await _repositories.restTimers.markAlertFired(
          rest.id,
          batchId: batchId,
          now: now,
        );
      } else {
        await _repositories.restTimers.cancel(rest.id, batchId: batchId);
      }
      return rest.id;
    });
  }

  @override
  Future<void> resumeWorkout(String workoutId) {
    return _repositories.workoutSessions.updateEndedAt(
      workoutId,
      endedAt: null,
    );
  }

  /// Deleting the Workout cancels all its rests with it (the soft delete
  /// cancels the Workout's children), so this returns the rest still marked
  /// running, for the caller to cancel its background schedule as Finish
  /// does.
  ///
  /// As with Finish, this includes a rest whose deadline has passed (the
  /// soft delete rewrites that row as cancelled): the schedule cancel is what
  /// removes its delivered "Rest over" notification (and, on Android, stops
  /// the end tone), which would otherwise outlive the Workout. A rest already
  /// marked expired had its schedule cancelled when the strip marked the end.
  @override
  Future<String?> deleteWorkout(String workoutId) {
    return _repositories.database.transaction(() async {
      final rest =
          await _repositories.restTimers.getCurrentForWorkout(workoutId);
      await _repositories.workoutSessions.softDelete(workoutId);
      return rest?.status == RestTimerStatus.running ? rest!.id : null;
    });
  }

  @override
  Future<String> copyWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  }) {
    return _repositories.workoutSessions.copyWorkout(
      workoutId,
      localDate: localDate,
      now: _now(),
    );
  }

  @override
  Future<void> moveWorkout({
    required String workoutId,
    required TrainingDayDate localDate,
  }) {
    return _repositories.workoutSessions.moveToTrainingDay(
      workoutId,
      localDate: localDate,
    );
  }

  @override
  Future<String> shareWorkout(String workoutId) {
    return _repositories.workoutSessions.shareSummary(workoutId);
  }

  Stream<HomeSummary> _watchSummary(TrainingDayDate localDate) {
    StreamSubscription<List<ExerciseRecord>>? exerciseSubscription;
    late final StreamSubscription<List<WorkoutSessionRecord>>
        workoutSubscription;
    StreamSubscription<List<WorkoutExerciseRecord>>?
        workoutExerciseSubscription;
    StreamSubscription<List<LoggedSetRecord>>? setSubscription;
    StreamSubscription<List<ExerciseGroupRecord>>? exerciseGroupSubscription;
    StreamSubscription<List<TemplateLinkRecord>>? templateLinkSubscription;
    late final StreamSubscription<List<WorkoutTemplateSummaryRecord>>
        templateSubscription;

    final controller = StreamController<HomeSummary>();
    List<ExerciseRecord>? latestExercises;
    List<WorkoutSessionRecord>? latestWorkouts;
    List<WorkoutExerciseRecord>? latestWorkoutExercises;
    List<LoggedSetRecord>? latestSets;
    List<ExerciseGroupRecord>? latestExerciseGroups;
    List<TemplateLinkRecord>? latestTemplateLinks;
    List<WorkoutTemplateSummaryRecord>? latestTemplates;
    // Rebuilt only after the links or the Templates change, not on every
    // Set write.
    Map<String, String>? templateNames;
    var subscribedWorkoutIds = const <String>{};
    var childSubscriptionVersion = 0;
    Set<String>? subscribedExerciseIds;
    var exerciseSubscriptionVersion = 0;
    HomeSummary? lastEmitted;

    void addIfChanged(HomeSummary summary) {
      if (lastEmitted == summary) {
        return;
      }
      lastEmitted = summary;
      controller.add(summary);
    }

    void emitIfReady() {
      final exercises = latestExercises;
      final workouts = latestWorkouts;
      final workoutExercises = latestWorkoutExercises;
      final sets = latestSets;
      final exerciseGroups = latestExerciseGroups;
      final templateLinks = latestTemplateLinks;
      final templates = latestTemplates;
      if (exercises == null ||
          workouts == null ||
          workoutExercises == null ||
          sets == null ||
          exerciseGroups == null ||
          templateLinks == null ||
          templates == null) {
        return;
      }

      addIfChanged(_homeSummaryFrom(
        exercises: exercises,
        workouts: workouts,
        workoutExercises: workoutExercises,
        sets: sets,
        exerciseGroups: exerciseGroups,
        templateNameByWorkoutId: templateNames ??=
            _templateNameByWorkoutId(templateLinks, templates),
        selectedDate: localDate,
      ));
    }

    void subscribeToExercises(List<WorkoutExerciseRecord> workoutExercises) {
      final nextExerciseIds = workoutExercises
          .map((workoutExercise) => workoutExercise.exerciseId)
          .toSet();
      final currentExerciseIds = subscribedExerciseIds;
      final isSameSubscription = currentExerciseIds != null &&
          _sameStringSet(nextExerciseIds, currentExerciseIds);
      if (isSameSubscription && exerciseSubscription != null) {
        return;
      }

      subscribedExerciseIds = nextExerciseIds;
      latestExercises = null;
      final version = ++exerciseSubscriptionVersion;

      unawaited(exerciseSubscription?.cancel());
      exerciseSubscription =
          _repositories.exercises.watchActiveByIds(nextExerciseIds).listen(
        (exercises) {
          if (version != exerciseSubscriptionVersion) {
            return;
          }
          latestExercises = exercises;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == exerciseSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
    }

    void subscribeToWorkoutRows(List<WorkoutSessionRecord> workouts) {
      final nextWorkoutIds = workouts.map((workout) => workout.id).toSet();
      if (_sameStringSet(nextWorkoutIds, subscribedWorkoutIds) &&
          workoutExerciseSubscription != null &&
          setSubscription != null &&
          exerciseGroupSubscription != null &&
          templateLinkSubscription != null) {
        return;
      }

      subscribedWorkoutIds = nextWorkoutIds;
      latestWorkoutExercises = null;
      latestSets = null;
      latestExerciseGroups = null;
      latestTemplateLinks = null;
      templateNames = null;
      final version = ++childSubscriptionVersion;

      unawaited(workoutExerciseSubscription?.cancel());
      unawaited(setSubscription?.cancel());
      unawaited(exerciseGroupSubscription?.cancel());
      unawaited(templateLinkSubscription?.cancel());
      workoutExerciseSubscription = _repositories.workoutExercises
          .watchActiveForWorkoutIds(nextWorkoutIds)
          .listen(
        (workoutExercises) {
          if (version != childSubscriptionVersion) {
            return;
          }
          latestWorkoutExercises = workoutExercises;
          subscribeToExercises(workoutExercises);
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == childSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
      setSubscription =
          _repositories.sets.watchActiveForWorkoutIds(nextWorkoutIds).listen(
        (sets) {
          if (version != childSubscriptionVersion) {
            return;
          }
          latestSets = sets;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == childSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
      exerciseGroupSubscription = _repositories.exerciseGroups
          .watchActiveForWorkoutIds(nextWorkoutIds)
          .listen(
        (groups) {
          if (version != childSubscriptionVersion) {
            return;
          }
          latestExerciseGroups = groups;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == childSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
      templateLinkSubscription = _repositories.templateMaterialize
          .watchByWorkoutIds(nextWorkoutIds)
          .listen(
        (links) {
          if (version != childSubscriptionVersion) {
            return;
          }
          latestTemplateLinks = links;
          templateNames = null;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == childSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
    }

    controller.onListen = () {
      // Archived Templates are included: a Workout started from a Template
      // that was archived later keeps its title.
      templateSubscription =
          _repositories.workoutTemplates.watchAllSummaries().listen(
        (templates) {
          latestTemplates = templates;
          templateNames = null;
          emitIfReady();
        },
        onError: controller.addError,
      );
      workoutSubscription = _repositories.workoutSessions
          .watchActiveForLocalDate(localDate)
          .listen(
        (workouts) {
          latestWorkouts = workouts;
          subscribeToWorkoutRows(workouts);
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      childSubscriptionVersion++;
      exerciseSubscriptionVersion++;
      await templateSubscription.cancel();
      await workoutSubscription.cancel();
      await workoutExerciseSubscription?.cancel();
      await setSubscription?.cancel();
      await exerciseGroupSubscription?.cancel();
      await templateLinkSubscription?.cancel();
      await exerciseSubscription?.cancel();
    };

    return controller.stream;
  }

  Stream<HomeWorkoutSummary?> _watchWorkout(String workoutId) {
    StreamSubscription<List<ExerciseRecord>>? exerciseSubscription;
    late final StreamSubscription<List<WorkoutSessionRecord>>
        workoutSubscription;
    late final StreamSubscription<List<WorkoutExerciseRecord>>
        workoutExerciseSubscription;
    late final StreamSubscription<List<LoggedSetRecord>> setSubscription;
    late final StreamSubscription<List<ExerciseGroupRecord>>
        exerciseGroupSubscription;
    late final StreamSubscription<List<TemplateLinkRecord>>
        templateLinkSubscription;
    late final StreamSubscription<List<WorkoutTemplateSummaryRecord>>
        templateSubscription;

    final controller = StreamController<HomeWorkoutSummary?>();
    List<ExerciseRecord>? latestExercises;
    List<WorkoutSessionRecord>? latestWorkouts;
    List<WorkoutExerciseRecord>? latestWorkoutExercises;
    List<LoggedSetRecord>? latestSets;
    List<ExerciseGroupRecord>? latestExerciseGroups;
    List<TemplateLinkRecord>? latestTemplateLinks;
    List<WorkoutTemplateSummaryRecord>? latestTemplates;
    // Cached as in `_watchSummary`.
    Map<String, String>? templateNames;
    HomeWorkoutSummary? lastEmitted;
    var emittedNull = false;
    var subscribedExerciseIds = const <String>{};
    var exerciseSubscriptionVersion = 0;

    void addIfChanged(HomeWorkoutSummary? workout) {
      if (workout == null) {
        if (emittedNull && lastEmitted == null) {
          return;
        }
        emittedNull = true;
        lastEmitted = null;
        controller.add(null);
        return;
      }

      if (lastEmitted == workout) {
        return;
      }
      emittedNull = false;
      lastEmitted = workout;
      controller.add(workout);
    }

    void emitIfReady() {
      final exercises = latestExercises;
      final workouts = latestWorkouts;
      final workoutExercises = latestWorkoutExercises;
      final sets = latestSets;
      final exerciseGroups = latestExerciseGroups;
      final templateLinks = latestTemplateLinks;
      final templates = latestTemplates;
      if (exercises == null ||
          workouts == null ||
          workoutExercises == null ||
          sets == null ||
          exerciseGroups == null ||
          templateLinks == null ||
          templates == null) {
        return;
      }

      final workout = workouts.where((row) => row.id == workoutId).firstOrNull;
      if (workout == null) {
        addIfChanged(null);
        return;
      }

      final summary = _homeSummaryFrom(
        exercises: exercises,
        workouts: <WorkoutSessionRecord>[workout],
        workoutExercises: workoutExercises,
        sets: sets,
        exerciseGroups: exerciseGroups,
        templateNameByWorkoutId: templateNames ??=
            _templateNameByWorkoutId(templateLinks, templates),
        selectedDate: workout.localDate,
      );
      addIfChanged(summary.workouts.single);
    }

    void subscribeToExercises(List<WorkoutExerciseRecord> workoutExercises) {
      final nextExerciseIds = workoutExercises
          .map((workoutExercise) => workoutExercise.exerciseId)
          .toSet();
      if (_sameStringSet(nextExerciseIds, subscribedExerciseIds) &&
          exerciseSubscription != null) {
        return;
      }

      subscribedExerciseIds = nextExerciseIds;
      latestExercises = null;
      final version = ++exerciseSubscriptionVersion;

      unawaited(exerciseSubscription?.cancel());
      exerciseSubscription =
          _repositories.exercises.watchActiveByIds(nextExerciseIds).listen(
        (exercises) {
          if (version != exerciseSubscriptionVersion) {
            return;
          }
          latestExercises = exercises;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == exerciseSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
    }

    controller.onListen = () {
      workoutSubscription = _repositories.workoutSessions
          .watchActiveByIds(<String>{workoutId}).listen(
        (workouts) {
          latestWorkouts = workouts;
          emitIfReady();
        },
        onError: controller.addError,
      );
      workoutExerciseSubscription = _repositories.workoutExercises
          .watchActiveForWorkout(workoutId)
          .listen(
        (workoutExercises) {
          latestWorkoutExercises = workoutExercises;
          subscribeToExercises(workoutExercises);
          emitIfReady();
        },
        onError: controller.addError,
      );
      setSubscription =
          _repositories.sets.watchActiveForWorkout(workoutId).listen(
        (sets) {
          latestSets = sets;
          emitIfReady();
        },
        onError: controller.addError,
      );
      exerciseGroupSubscription =
          _repositories.exerciseGroups.watchActiveForWorkout(workoutId).listen(
        (groups) {
          latestExerciseGroups = groups;
          emitIfReady();
        },
        onError: controller.addError,
      );
      templateLinkSubscription = _repositories.templateMaterialize
          .watchByWorkoutIds(<String>{workoutId}).listen(
        (links) {
          latestTemplateLinks = links;
          templateNames = null;
          emitIfReady();
        },
        onError: controller.addError,
      );
      // Archived Templates included, as in `_watchSummary`.
      templateSubscription =
          _repositories.workoutTemplates.watchAllSummaries().listen(
        (templates) {
          latestTemplates = templates;
          templateNames = null;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      exerciseSubscriptionVersion++;
      await exerciseSubscription?.cancel();
      await workoutSubscription.cancel();
      await workoutExerciseSubscription.cancel();
      await setSubscription.cancel();
      await exerciseGroupSubscription.cancel();
      await templateLinkSubscription.cancel();
      await templateSubscription.cancel();
    };

    return controller.stream;
  }
}

class HomeSummary {
  HomeSummary({
    required this.title,
    required this.selectedDate,
    required this.status,
    Iterable<HomeWorkoutSummary> workouts = const <HomeWorkoutSummary>[],
    Iterable<HomeWorkoutExerciseSummary> workoutExercises =
        const <HomeWorkoutExerciseSummary>[],
    Iterable<HomeExerciseSummary> exercises = const <HomeExerciseSummary>[],
    Iterable<HomeSetSummary> sets = const <HomeSetSummary>[],
  })  : workouts = List<HomeWorkoutSummary>.unmodifiable(workouts),
        workoutExercises = List<HomeWorkoutExerciseSummary>.unmodifiable(
          workoutExercises,
        ),
        exercises = List<HomeExerciseSummary>.unmodifiable(exercises),
        sets = List<HomeSetSummary>.unmodifiable(sets);

  final String title;
  final TrainingDayDate selectedDate;
  final String status;
  final List<HomeWorkoutSummary> workouts;
  final List<HomeWorkoutExerciseSummary> workoutExercises;
  final List<HomeExerciseSummary> exercises;
  final List<HomeSetSummary> sets;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeSummary &&
            runtimeType == other.runtimeType &&
            title == other.title &&
            selectedDate == other.selectedDate &&
            status == other.status &&
            _listEquals(other.workouts, workouts) &&
            _listEquals(other.workoutExercises, workoutExercises) &&
            _listEquals(other.exercises, exercises) &&
            _listEquals(other.sets, sets);
  }

  @override
  int get hashCode => Object.hash(
        title,
        selectedDate,
        status,
        Object.hashAll(workouts),
        Object.hashAll(workoutExercises),
        Object.hashAll(exercises),
        Object.hashAll(sets),
      );
}

class HomeWorkoutSummary {
  HomeWorkoutSummary({
    required this.id,
    required this.startedAt,
    this.localDate,
    this.endedAt,
    this.comment,
    this.focusId,
    this.templateName,
    Iterable<HomeWorkoutExerciseSummary> workoutExercises =
        const <HomeWorkoutExerciseSummary>[],
    Iterable<HomeExerciseGroupSummary> exerciseGroups =
        const <HomeExerciseGroupSummary>[],
  })  : workoutExercises = List<HomeWorkoutExerciseSummary>.unmodifiable(
          workoutExercises,
        ),
        exerciseGroups = List<HomeExerciseGroupSummary>.unmodifiable(
          exerciseGroups,
        );

  final String id;
  final DateTime startedAt;
  final TrainingDayDate? localDate;
  final DateTime? endedAt;
  final String? comment;
  final String? focusId;

  /// The current name of the Workout Template this Workout was started
  /// from, archived Templates included; null when it has no Template Link.
  /// Read through the link on every emission, never snapshotted, so a
  /// renamed Template renames its Workouts, past ones included.
  final String? templateName;
  final List<HomeWorkoutExerciseSummary> workoutExercises;
  final List<HomeExerciseGroupSummary> exerciseGroups;

  Duration? get duration => endedAt?.difference(startedAt);
  bool get isOpen => endedAt == null;
  int get setCount {
    var count = 0;
    for (final exercise in workoutExercises) {
      count += exercise.sets.length;
    }
    return count;
  }

  /// The Performed Sets across [workoutExercises].
  int get performedSetCount {
    var count = 0;
    for (final exercise in workoutExercises) {
      count += exercise.performedCount;
    }
    return count;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeWorkoutSummary &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            startedAt == other.startedAt &&
            localDate == other.localDate &&
            endedAt == other.endedAt &&
            comment == other.comment &&
            focusId == other.focusId &&
            templateName == other.templateName &&
            _listEquals(other.workoutExercises, workoutExercises) &&
            _listEquals(other.exerciseGroups, exerciseGroups);
  }

  @override
  int get hashCode => Object.hash(
        id,
        startedAt,
        localDate,
        endedAt,
        comment,
        focusId,
        templateName,
        Object.hashAll(workoutExercises),
        Object.hashAll(exerciseGroups),
      );
}

class HomeExerciseGroupSummary {
  HomeExerciseGroupSummary({
    required this.id,
    required this.name,
    required this.colorHex,
    required Iterable<String> workoutExerciseIds,
  }) : workoutExerciseIds = List<String>.unmodifiable(workoutExerciseIds);

  final String id;
  final String name;
  final String colorHex;
  final List<String> workoutExerciseIds;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeExerciseGroupSummary &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            name == other.name &&
            colorHex == other.colorHex &&
            _listEquals(other.workoutExerciseIds, workoutExerciseIds);
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        colorHex,
        Object.hashAll(workoutExerciseIds),
      );
}

class HomeWorkoutExerciseSummary {
  HomeWorkoutExerciseSummary({
    required this.id,
    required this.workoutId,
    required this.exerciseId,
    required this.name,
    required this.type,
    Iterable<HomeSetSummary> sets = const <HomeSetSummary>[],
  }) : sets = List<HomeSetSummary>.unmodifiable(sets);

  final String id;
  final String workoutId;
  final String exerciseId;
  final String name;
  final ExerciseType type;
  final List<HomeSetSummary> sets;
  int get setCount => sets.length;

  /// [sets] read by `progressExerciseFor`, the rule the Navigation Panel
  /// and the Training Screen use too. Its group is left out: the Workout
  /// screen adds it from [HomeWorkoutSummary.exerciseGroups].
  late final ProgressExercise _progress = progressExerciseFor(
    workoutExerciseId: id,
    sets: sets.map(
      (set) => (isCompleted: set.isCompleted, performedAt: set.performedAt),
    ),
  );

  /// The Performed Sets (complete) among [sets].
  int get performedCount => _progress.performed;

  /// The Planned Sets (not complete) among [sets].
  int get plannedCount => _progress.planned;

  /// The latest `performedAt` over the Performed Sets, the input
  /// `currentExerciseFor` orders by; null when none has one.
  DateTime? get latestPerformedAt => _progress.latestPerformedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeWorkoutExerciseSummary &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            workoutId == other.workoutId &&
            exerciseId == other.exerciseId &&
            name == other.name &&
            type == other.type &&
            _listEquals(other.sets, sets);
  }

  @override
  int get hashCode => Object.hash(
        id,
        workoutId,
        exerciseId,
        name,
        type,
        Object.hashAll(sets),
      );
}

class HomeExerciseSummary {
  const HomeExerciseSummary({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeExerciseSummary &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            name == other.name;
  }

  @override
  int get hashCode => Object.hash(id, name);
}

class HomeSetSummary {
  const HomeSetSummary({
    required this.id,
    required this.description,
    this.isCompleted = false,
    this.performedAt,
  });

  final String id;
  final String description;
  final bool isCompleted;
  final DateTime? performedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeSetSummary &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            description == other.description &&
            isCompleted == other.isCompleted &&
            performedAt == other.performedAt;
  }

  @override
  int get hashCode => Object.hash(id, description, isCompleted, performedAt);
}

HomeSummary _homeSummaryFrom({
  required List<ExerciseRecord> exercises,
  required List<WorkoutSessionRecord> workouts,
  required List<WorkoutExerciseRecord> workoutExercises,
  required List<LoggedSetRecord> sets,
  required TrainingDayDate selectedDate,
  List<ExerciseGroupRecord> exerciseGroups = const <ExerciseGroupRecord>[],
  Map<String, String> templateNameByWorkoutId = const <String, String>{},
}) {
  final workoutIds = workouts.map((workout) => workout.id).toSet();
  final exerciseById = <String, ExerciseRecord>{
    for (final exercise in exercises) exercise.id: exercise,
  };
  final trainingDaySets = sets
      .where((set) => workoutIds.contains(set.workoutId))
      .toList(growable: false);
  final trainingDayWorkoutExercises = workoutExercises
      .where(
          (workoutExercise) => workoutIds.contains(workoutExercise.workoutId))
      .toList(growable: false);
  // One summary per Set, in step with trainingDaySets, shared by the
  // Workout Exercises' lists and HomeSummary.sets.
  final homeSets = <HomeSetSummary>[
    for (final set in trainingDaySets)
      HomeSetSummary(
        id: set.id,
        description: _formatSet(set, exerciseById[set.exerciseId]),
        isCompleted: set.isCompleted,
        performedAt: set.performedAt,
      ),
  ];
  final setsByWorkoutExerciseKey = <String, List<HomeSetSummary>>{};
  for (var index = 0; index < trainingDaySets.length; index += 1) {
    final set = trainingDaySets[index];
    final key = _workoutExerciseKey(set.workoutId, set.exerciseId);
    setsByWorkoutExerciseKey
        .putIfAbsent(key, () => <HomeSetSummary>[])
        .add(homeSets[index]);
  }

  final performedSets = trainingDaySets.where((set) => set.isCompleted);
  final status = _formatTrainingDayStatus(
    workoutCount: performedSets.map((set) => set.workoutId).toSet().length,
    setCount: performedSets.length,
  );

  final homeWorkoutExercises = trainingDayWorkoutExercises.map(
    (workoutExercise) {
      final exercise = exerciseById[workoutExercise.exerciseId];
      final key = _workoutExerciseKey(
        workoutExercise.workoutId,
        workoutExercise.exerciseId,
      );
      final sets = setsByWorkoutExerciseKey[key] ?? const <HomeSetSummary>[];
      return HomeWorkoutExerciseSummary(
        id: workoutExercise.id,
        workoutId: workoutExercise.workoutId,
        exerciseId: workoutExercise.exerciseId,
        name: exercise?.name ?? 'Unknown exercise',
        type: exercise?.type ?? ExerciseType.empty,
        sets: List<HomeSetSummary>.unmodifiable(sets),
      );
    },
  ).toList(growable: false);
  final workoutExercisesByWorkoutId =
      <String, List<HomeWorkoutExerciseSummary>>{};
  for (final workoutExercise in homeWorkoutExercises) {
    workoutExercisesByWorkoutId
        .putIfAbsent(
          workoutExercise.workoutId,
          () => <HomeWorkoutExerciseSummary>[],
        )
        .add(workoutExercise);
  }

  return HomeSummary(
    title: 'Training Day',
    selectedDate: selectedDate,
    status: status,
    workouts: workouts
        .map(
          (workout) => HomeWorkoutSummary(
            id: workout.id,
            startedAt: workout.startedAt,
            localDate: workout.localDate,
            endedAt: workout.endedAt,
            comment: workout.comment,
            focusId: workout.focusId,
            templateName: templateNameByWorkoutId[workout.id],
            workoutExercises: List<HomeWorkoutExerciseSummary>.unmodifiable(
              workoutExercisesByWorkoutId[workout.id] ??
                  const <HomeWorkoutExerciseSummary>[],
            ),
            exerciseGroups: exerciseGroups
                .where((group) => group.workoutId == workout.id)
                .map(
                  (group) => HomeExerciseGroupSummary(
                    id: group.id,
                    name: group.name,
                    colorHex: group.colorHex,
                    workoutExerciseIds: group.workoutExerciseIds,
                  ),
                ),
          ),
        )
        .toList(growable: false),
    workoutExercises: homeWorkoutExercises,
    exercises: exercises
        .map(
          (exercise) => HomeExerciseSummary(
            id: exercise.id,
            name: exercise.name,
          ),
        )
        .toList(growable: false),
    sets: homeSets,
  );
}

/// One Set's line: the exercise name, then load × reps when it has reps.
/// On an exercise whose type has a load, a Set with no load (nothing was
/// remembered for it) shows "–" and the exercise's default load unit, as in
/// "Bench Press - – kg x 8" (docs/designs/exercise-memory.md, item 9).
String _formatSet(LoggedSetRecord set, ExerciseRecord? exercise) {
  final load = set.values.load;
  final reps = set.values.reps;
  final exerciseName = exercise?.name ?? 'Unknown exercise';
  if (reps == null) {
    return exerciseName;
  }
  if (load != null) {
    return '$exerciseName - ${load.entered} ${_unitLabel(load.unit)} x '
        '${reps.entered}';
  }
  if (exercise != null && showsNoLoad(set.values, exercise.type)) {
    final noLoad = noLoadSegment(
      noLoadPlaceholder,
      _unitLabel(exercise.defaultLoadUnit),
    );
    return '$exerciseName - $noLoad x ${reps.entered}';
  }
  return exerciseName;
}

String _workoutExerciseKey(String workoutId, String exerciseId) {
  return '$workoutId::$exerciseId';
}

/// The day status line, from the Workouts that hold at least one Performed
/// Set ([workoutCount]) and their Performed Sets ([setCount]).
///
/// Planned Sets never count as training, so a day whose only Workout was
/// started from a Template and not yet logged reads "No workout started",
/// as an empty day does.
String _formatTrainingDayStatus({
  required int workoutCount,
  required int setCount,
}) {
  if (workoutCount == 0) {
    return 'No workout started';
  }

  final workoutLabel =
      workoutCount == 1 ? '1 workout' : '$workoutCount workouts';
  final setLabel = setCount == 1 ? '1 set' : '$setCount sets';
  return '$workoutLabel - $setLabel';
}

/// Each linked Workout's Template name; a link whose Template is missing
/// from [templates] is left out, so that Workout falls back to "Workout".
Map<String, String> _templateNameByWorkoutId(
  List<TemplateLinkRecord> links,
  List<WorkoutTemplateSummaryRecord> templates,
) {
  if (links.isEmpty) {
    return const <String, String>{};
  }
  final nameByTemplateId = <String, String>{
    for (final template in templates) template.id: template.name,
  };
  return <String, String>{
    for (final link in links)
      if (nameByTemplateId[link.workoutTemplateId] case final name?)
        link.workoutId: name,
  };
}

String _unitLabel(TrainingUnit unit) {
  return switch (unit) {
    TrainingUnit.kilogram => 'kg',
    TrainingUnit.pound => 'lb',
    TrainingUnit.repetition => 'reps',
    TrainingUnit.second => 'sec',
    TrainingUnit.kilometer => 'km',
    TrainingUnit.mile => 'mi',
  };
}

bool _listEquals<T>(List<T> left, List<T> right) {
  if (left.length != right.length) {
    return false;
  }

  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }

  return true;
}

bool _sameStringSet(Set<String> left, Set<String> right) {
  return left.length == right.length && left.containsAll(right);
}
