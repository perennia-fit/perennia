import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/analytics/exercise_analytics.dart';
import '../../domain/body_tracker/measurement_validation.dart';
import '../../domain/common/local_clock.dart';
import '../../domain/effect/effect.dart';
import '../../domain/labs/lab_result.dart';
import '../../domain/labs/lab_result_collapse.dart';
import '../../domain/labs/lab_result_validation.dart';
import '../../domain/labs/lab_test.dart';
import '../../domain/labs/lab_test_catalogue.generated.dart';
import '../../domain/metrics/reading_normalization.dart';
import '../../domain/nutrition/meal_type_proposal.dart';
import '../../domain/nutrition/meal_validation.dart';
import '../../domain/nutrition/nutrition.dart';
import '../../domain/nutrition/nutrition_day_assembly.dart';
import '../../domain/nutrition/nutrition_import.dart';
import '../../domain/profile/user_profile.dart';
import '../../domain/profile/user_profile_validation.dart';
import '../../domain/protocols/compound_purposes.dart';
import '../../domain/protocols/dose_validation.dart';
import '../../domain/protocols/protocol_plan.dart';
import '../../domain/protocols/protocol_plan_days.dart'
    show dayStatuses, planDays, protocolCycleFromStart, scheduleDaysFromStart;
import '../../domain/protocols/protocol_plan_validation.dart';
import '../../domain/protocols/protocol_validation.dart';
import '../../domain/protocols/protocols.dart';
import '../../domain/settings/account_settings.dart';
import '../../domain/settings/settings_validation.dart';
import '../../domain/training/exercise_catalog_merge.dart';
import '../../domain/training/exercise_memory.dart';
import '../../domain/training/plan_logging.dart'
    show carryForwardFor, defaultRestAfter;
import '../../domain/training/plan_validation.dart' as plan_validation;
import '../../domain/training/routine_cadence.dart';
import '../../domain/training/routine_up_next.dart';
import '../../domain/training/set_validation.dart';
import '../../domain/training/template_divergence.dart';
import '../../domain/training/template_materialize.dart';
import '../../domain/training/training_day.dart';
import '../../domain/training/training_dimensions.dart';
import '../../domain/training/training_progress.dart';
import '../../domain/training/training_records.dart';
import '../../domain/training/workout_capture.dart';
import '../../domain/training/workout_share_summary.dart';
import '../../features/nutrition/import/csv_parser.dart' show escapeCsvField;
import '../app_version.dart';
import '../infra/activity_log_writer.dart';
import '../infra/id_factory.dart';
import '../infra/write_context.dart';
import '../local/app_database.dart';
import '../local/uuid_v7.dart';
import '../seeds/otc_compound_seed.dart';
import '../seeds/platform_exercise_seed.dart';
import '../seeds/usda_food_seed.dart';
import '../sync/sync_lww.dart';

export '../../domain/body_tracker/measurement_validation.dart'
    show
        MeasurementValidationWarning,
        MeasurementValidationWarningCode,
        MeasurementValueException,
        MeasurementValueValidation;
export '../../domain/effect/effect.dart';
export '../../domain/nutrition/meal_validation.dart'
    show
        MealTimeInput,
        MealValidationException,
        MealValidationIssue,
        MealValidationLimits,
        MealValidationResult,
        validateMealTime;
export '../../domain/nutrition/nutrition.dart';
export '../../domain/nutrition/nutrition_import.dart';
export '../../domain/protocols/compound_purposes.dart';
export '../../domain/protocols/dose_validation.dart'
    show
        DoseValidationException,
        DoseValidationIssue,
        DoseValidationLimits,
        DoseValidationResult,
        DoseUnitLimit,
        validateDose;
export '../../domain/protocols/protocol_plan.dart';
export '../../domain/protocols/protocols.dart';
export '../../domain/training/routine_cadence.dart';
export '../../domain/training/routine_up_next.dart'
    show
        RoutineUpNextSuggestion,
        UpNextCard,
        UpNextRoutineEntry,
        UpNextTemplateLinkFact,
        deriveRoutineUpNext;
export '../../domain/training/template_divergence.dart'
    show
        TemplateDivergenceExerciseRef,
        TemplateDivergencePrescriptionMode,
        TemplateDivergenceResult;
export '../../domain/training/training_records.dart';
export '../../domain/training/workout_capture.dart';
export '../../domain/training/set_validation.dart'
    show
        NutrientValidationException,
        NutrientValidationLimits,
        NutrientValidationResult,
        SetValidationException,
        SetValidationIssue,
        SetValidationLimits,
        SetValidationResult,
        validateNutritionGoalTargets;

part 'csv_export_repository.dart';
part 'focus_repository.dart';
part 'lab_results_repository.dart';
part 'purpose_repository.dart';
part 'portable_archive_repository.dart';
part 'plan_sync_repository.dart';
part 'protocol_plan_repository.dart';
part 'routine_plan_repository.dart';
part 'routine_up_next_repository.dart';
part 'template_divergence_repository.dart';
part 'template_materialize_repository.dart';
part 'user_profile_repository.dart';
part 'workout_capture_repository.dart';
part 'workout_template_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase.openDefault();
  ref.onDispose(database.close);
  return database;
});

final trainingRepositoriesProvider = Provider<TrainingRepositories>((ref) {
  return TrainingRepositories(ref.watch(appDatabaseProvider));
});

class TrainingRepositories {
  TrainingRepositories(
    this.database, {
    UuidV7Generator? uuidGenerator,
    PlatformExerciseSeedSource? platformSeedSource,
    UsdaFoodSeedSource? usdaFoodSeedSource,
    OtcCompoundSeedSource? otcCompoundSeedSource,
  }) : uuidGenerator = uuidGenerator ?? UuidV7Generator() {
    activityLog = ActivityLogRepository._(this);
    catalog = CatalogRepository._(
      this,
      platformSeedSource ?? const AssetPlatformExerciseSeedSource(),
    );
    focuses = FocusRepository._(this);
    exercises = ExerciseRepository._(this);
    workoutSessions = WorkoutSessionRepository._(this);
    workoutExercises = WorkoutExerciseRepository._(this);
    exerciseGroups = ExerciseGroupRepository._(this);
    workoutCapture = WorkoutCaptureRepository._(this);
    workoutTemplates = WorkoutTemplateRepository._(this);
    routinePlans = RoutinePlanRepository._(this);
    routineUpNext = RoutineUpNextRepository._(this);
    protocolPlan = ProtocolPlanRepository._(this);
    templateMaterialize = TemplateMaterializeRepository._(this);
    templateDivergence = TemplateDivergenceRepository._(this);
    sets = LoggedSetRepository._(this);
    platformFoods = PlatformFoodRepository._(
      usdaFoodSeedSource ?? const AssetUsdaFoodSeedSource(),
    );
    nutrition = NutritionRepository._(this);
    accountSettings = AccountSettingsRepository._(this);
    userProfile = UserProfileRepository._(this);
    protocols = ProtocolsRepository._(
      this,
      otcCompoundSeedSource ?? const DefaultOtcCompoundSeedSource(),
    );
    effect = EffectRepository._(this);
    restTimers = RestTimerRepository._(this);
    measurements = MeasurementRepository._(this);
    metrics = MetricRepository._(this);
    csvExports = CsvExportRepository._(this);
    portableArchives = PortableArchiveRepository._(this);
  }

  final AppDatabase database;
  final UuidV7Generator uuidGenerator;

  // The shared write plumbing. Every repository reaches it through this
  // facade for now; constructor injection replaces that in a later phase.
  late final IdFactory _ids = IdFactory(uuidGenerator);
  late final WriteContextFactory _writeContexts = WriteContextFactory(_ids);
  late final ActivityLogWriter _activityLogWriter =
      ActivityLogWriter(database, _ids);

  late final ActivityLogRepository activityLog;
  late final CatalogRepository catalog;
  late final FocusRepository focuses;
  late final ExerciseRepository exercises;
  late final WorkoutSessionRepository workoutSessions;
  late final WorkoutExerciseRepository workoutExercises;
  late final ExerciseGroupRepository exerciseGroups;
  late final WorkoutCaptureRepository workoutCapture;
  late final WorkoutTemplateRepository workoutTemplates;
  late final RoutinePlanRepository routinePlans;
  late final RoutineUpNextRepository routineUpNext;
  late final ProtocolPlanRepository protocolPlan;
  late final TemplateMaterializeRepository templateMaterialize;
  late final TemplateDivergenceRepository templateDivergence;
  late final LoggedSetRepository sets;
  late final PlatformFoodRepository platformFoods;
  late final NutritionRepository nutrition;
  late final AccountSettingsRepository accountSettings;
  late final UserProfileRepository userProfile;
  late final ProtocolsRepository protocols;
  late final EffectRepository effect;
  late final RestTimerRepository restTimers;
  late final MeasurementRepository measurements;
  late final MetricRepository metrics;
  late final LabResultsRepository labResults = LabResultsRepository._(this);
  late final CsvExportRepository csvExports;
  late final PortableArchiveRepository portableArchives;

  /// Every table "Erase all data" clears, children before parents. A test
  /// pins this list plus the kept tables (Settings, integration consents, the
  /// Activity Log, caches, sync bookkeeping) to the whole schema, so a new
  /// table cannot be silently left out of the erase.
  static const eraseTableNames = <String>[
    AppDatabase.loggedSetsTable,
    AppDatabase.restTimersTable,
    AppDatabase.intervalTimersTable,
    AppDatabase.exerciseGroupMembersTable,
    AppDatabase.exerciseGroupsTable,
    AppDatabase.workoutExercisesTable,
    AppDatabase.templateLinksTable,
    AppDatabase.workoutSessionsTable,
    AppDatabase.routineEntriesTable,
    AppDatabase.planRoutinesTable,
    AppDatabase.templateGroupMembersTable,
    AppDatabase.templateGroupsTable,
    AppDatabase.prescriptionsTable,
    AppDatabase.templateExercisesTable,
    AppDatabase.workoutTemplatesTable,
    AppDatabase.exercisesTable,
    AppDatabase.exerciseCategoriesTable,
    AppDatabase.focusesTable,
    AppDatabase.foodEntriesTable,
    AppDatabase.mealsTable,
    AppDatabase.foodsTable,
    AppDatabase.mealTypesTable,
    AppDatabase.nutritionGoalsTable,
    AppDatabase.userProfileSectionsTable,
    AppDatabase.measurementEntriesTable,
    AppDatabase.measurementsTable,
    AppDatabase.metricReadingsTable,
    AppDatabase.metricsTable,
    AppDatabase.dosesTable,
    AppDatabase.protocolSkipsTable,
    AppDatabase.schedulesTable,
    AppDatabase.protocolTargetOutcomesTable,
    AppDatabase.protocolCompoundsTable,
    AppDatabase.protocolsTable,
    AppDatabase.compoundsTable,
    AppDatabase.purposesTable,
  ];

  /// Erases every authored domain (the [eraseTableNames] tables) on this
  /// device and, through Synced Mode, everywhere else.
  ///
  /// Each erased row is soft-deleted and gets an Activity Log tombstone in one
  /// batch. Sync push reads only the Activity Log, so a row without one would
  /// stay on the server and on other devices; the batch also keeps the erase
  /// recoverable with an undo. Settings and integration consents are not
  /// authored log data and stay. So do rows the bundled seeds own. Platform
  /// Library rows stay because a hidden one must keep resolving for a Set that
  /// arrives later, and the launch pass would reinstate an erased one. The OTC
  /// Compounds, starter Purposes, starter Focuses, seed categories and default
  /// Meal Types stay because those seeds skip ids they have already written, so
  /// an erased seed row would never return.
  Future<void> eraseAllData() async {
    final seedOwnedIds = await _seedOwnedIdsForErase();
    final context = _writeContexts.create(actor: 'settings');
    await database.transaction(() async {
      for (final table in eraseTableNames) {
        await _eraseTable(
          table,
          context,
          keepIds: seedOwnedIds[table] ?? const <String>{},
        );
      }
    });
  }

  Future<Map<String, Set<String>>> _seedOwnedIdsForErase() async {
    final platformSeed = await catalog._platformSeedSource.load();
    final platformExercises = await (database.select(database.exercises)
          ..where(
            (row) =>
                row.libraryOrigin.equals(ExerciseLibraryOrigin.platform.name),
          ))
        .get();
    return <String, Set<String>>{
      AppDatabase.exercisesTable:
          platformExercises.map((row) => row.id).toSet(),
      AppDatabase.exerciseCategoriesTable:
          platformSeed.categories.map((category) => category.id).toSet(),
      AppDatabase.focusesTable:
          platformSeed.focuses.map((focus) => focus.id).toSet(),
      AppDatabase.mealTypesTable: NutritionRepository._defaultMealTypes
          .map((mealType) => mealType.id)
          .toSet(),
      AppDatabase.compoundsTable:
          protocols._otcSeedSource.load().map((seed) => seed.id).toSet(),
      AppDatabase.purposesTable:
          starterPurposes.map((purpose) => purpose.id).toSet(),
    };
  }

  Future<void> _eraseTable(
    String entityTable,
    WriteContext context, {
    required Set<String> keepIds,
  }) async {
    final table = database.allTables.singleWhere(
      (candidate) => candidate.actualTableName == entityTable,
    );
    final liveRows = await database.customSelect(
      'SELECT id FROM $entityTable WHERE deleted_at IS NULL',
      readsFrom: <TableInfo<Table, Object?>>{table},
    ).get();
    for (final liveRow in liveRows) {
      final id = liveRow.read<String>('id');
      if (keepIds.contains(id)) {
        continue;
      }
      final before = await activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );
      await database.customUpdate(
        'UPDATE $entityTable SET updated_at = ?, deleted_at = ? WHERE id = ?',
        variables: <Variable<Object>>[
          Variable<DateTime>(context.timestamp),
          Variable<DateTime>(context.timestamp),
          Variable<String>(id),
        ],
        updates: <TableInfo<Table, Object?>>{table},
        updateKind: UpdateKind.update,
      );
      await _activityLogWriter.append(
        context,
        entityTable: entityTable,
        entityId: id,
        beforeImage: before,
        afterImage: await activityLog._currentImageFor(
          entityTable: entityTable,
          entityId: id,
        ),
      );
    }
  }

  Future<LogWorkoutResult> logWorkoutWithSet(
    WorkoutSessionDraft workout,
    LoggedSetDraft set, {
    String actor = 'app',
  }) {
    final context = _writeContexts.create(actor: actor);

    return database.transaction(() async {
      final workoutId = await workoutSessions._create(workout, context);
      final setId = await sets._create(
        set.copyWith(workoutId: workoutId),
        context,
      );

      return LogWorkoutResult(
        batchId: context.batchId,
        workoutSessionId: workoutId,
        loggedSetId: setId,
      );
    });
  }

  Future<WorkoutPlanLogResult> logWorkoutPlan(
    WorkoutSessionDraft workout, {
    required List<WorkoutPlanExerciseDraft> exercises,
    String actor = 'app',
  }) {
    if (exercises.isEmpty) {
      throw ArgumentError.value(
        exercises,
        'exercises',
        'A workout plan requires at least one selected exercise.',
      );
    }

    final context = _writeContexts.create(actor: actor);

    return database.transaction(() async {
      final workoutId = await workoutSessions._create(workout, context);
      final workoutExerciseIds = <String>[];
      final loggedSetIds = <String>[];
      var nextSetPosition = 0;

      for (final exercise in exercises) {
        final workoutExerciseId = await workoutExercises._create(
          WorkoutExerciseDraft(
            workoutId: workoutId,
            exerciseId: exercise.exerciseId,
          ),
          context,
        );
        workoutExerciseIds.add(workoutExerciseId);

        for (final set in exercise.sets) {
          final setId = await sets._create(
            LoggedSetDraft(
              workoutId: workoutId,
              exerciseId: exercise.exerciseId,
              position: nextSetPosition,
              values: set.values,
              plannedRestAfter: set.plannedRestAfter,
            ),
            context,
          );
          loggedSetIds.add(setId);
          nextSetPosition += 1;
        }
      }

      return WorkoutPlanLogResult(
        batchId: context.batchId,
        workoutId: workoutId,
        workoutExerciseIds: List<String>.unmodifiable(workoutExerciseIds),
        loggedSetIds: List<String>.unmodifiable(loggedSetIds),
      );
    });
  }

  String createId(DateTime timestamp) => _ids.create(timestamp);
}

class CatalogRepository {
  CatalogRepository._(
    this._repositories,
    this._platformSeedSource,
  );

  final TrainingRepositories _repositories;
  final PlatformExerciseSeedSource _platformSeedSource;
  Future<void>? _platformSeedFuture;

  AppDatabase get _database => _repositories.database;

  Future<void> ensurePlatformLibrarySeeded({
    String actor = 'platform_seed',
  }) {
    final existingFuture = _platformSeedFuture;
    if (existingFuture != null) {
      return existingFuture;
    }

    late final Future<void> nextFuture;
    nextFuture = _ensurePlatformLibrarySeeded(actor: actor).catchError(
      (Object error, StackTrace stackTrace) {
        if (identical(_platformSeedFuture, nextFuture)) {
          _platformSeedFuture = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _platformSeedFuture = nextFuture;
    return nextFuture;
  }

  Future<void> _ensurePlatformLibrarySeeded({
    required String actor,
  }) async {
    final seed = await _platformSeedSource.load();
    if (seed.categories.isEmpty &&
        seed.focuses.isEmpty &&
        seed.exercises.isEmpty &&
        seed.retired.isEmpty) {
      return;
    }

    final context = _repositories._writeContexts.create(actor: actor);

    await _database.transaction(() async {
      final existingCategoryIds =
          (await _database.select(_database.exerciseCategories).get())
              .map((row) => row.id)
              .toSet();

      for (final category in seed.categories) {
        if (existingCategoryIds.contains(category.id)) {
          continue;
        }

        await _database.into(_database.exerciseCategories).insert(
              ExerciseCategoriesCompanion.insert(
                id: category.id,
                name: category.name,
                sortOrder: category.sortOrder,
                colorHex: category.colorHex,
                updatedAt: category.updatedAt,
              ),
            );
        final after = await _requireCategoryRow(category.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.exerciseCategoriesTable,
          entityId: category.id,
          beforeImage: null,
          afterImage: _exerciseCategoryImage(after),
        );
      }

      await _reconcilePlatformExercises(seed, context);

      await _repositories.focuses._seedStarterFocuses(seed.focuses, context);
    });
  }

  /// Makes this device's exercise rows agree with the bundled seed, by the
  /// table in `docs/designs/platform-library-updates.md`: a live seed id gets
  /// the seed's fields, a retired one is kept if used and hidden otherwise.
  ///
  /// It compares fields and not versions, so it is idempotent: with nothing to
  /// change it writes nothing, and a new library needs no new migration code.
  /// Only written rows are re-read, so a launch with no change does no per-row
  /// reads. A User Library row is never touched, whatever its id, and neither
  /// is a Platform row in neither list.
  ///
  /// `isFavorite`, `loadMode`, `defaultLoadUnit`, `isUnilateral` and `usesRpe`
  /// are never written on an existing row, and a live row's Exercise Type is
  /// never corrected in place: changing one means retiring the id. The one
  /// exception is a stored value no reader can parse, which an imported archive
  /// can write, because it would otherwise fail every read of the row.
  Future<void> _reconcilePlatformExercises(
    PlatformExerciseSeed seed,
    WriteContext context,
  ) async {
    final rowsById = <String, ExerciseRow>{
      for (final row in await _database.select(_database.exercises).get())
        row.id: row,
    };
    final usedIds = await _usedRetiredExerciseIds(<String>[
      for (final retired in seed.retired)
        if (rowsById[retired.id]?.libraryOrigin ==
            ExerciseLibraryOrigin.platform.name)
          retired.id,
    ]);

    // The bundled seed is not guaranteed to be id-sorted, so sort copies. The
    // write order is what fixes the order of the Activity Log entries.
    final exercises = seed.exercises.toList()
      ..sort((left, right) => left.id.compareTo(right.id));
    for (final exercise in exercises) {
      final row = rowsById[exercise.id];
      if (row == null) {
        await _insertPlatformExercise(
          exercise,
          deletedAt: null,
          context: context,
        );
        continue;
      }
      if (row.libraryOrigin != ExerciseLibraryOrigin.platform.name) {
        continue;
      }
      if (row.deletedAt == null && _platformFieldsMatch(row, exercise)) {
        continue;
      }
      await _writeReconciledExercise(
        row,
        _withUnreadableFieldsRepaired(
          _seedFieldsCompanion(exercise),
          row,
          exercise,
        ).copyWith(
          updatedAt: Value<DateTime>(exercise.updatedAt),
          deletedAt: const Value<DateTime?>(null),
        ),
        context,
      );
    }

    final retiredExercises = seed.retired.toList()
      ..sort((left, right) => left.id.compareTo(right.id));
    for (final retired in retiredExercises) {
      final row = rowsById[retired.id];
      if (row == null) {
        // Hidden, not absent: logged_sets, workout_exercises and
        // template_exercises all have foreign keys to exercises, and a Set for
        // this id can still arrive from another device or an old backup.
        await _insertPlatformExercise(
          retired,
          deletedAt: retired.retiredAt,
          context: context,
        );
        continue;
      }
      if (row.libraryOrigin != ExerciseLibraryOrigin.platform.name) {
        continue;
      }
      if (usedIds.contains(retired.id)) {
        await _keepRetiredExercise(row, retired, context);
      } else {
        await _hideRetiredExercise(row, retired, context);
      }
    }
  }

  /// The retired [candidateIds] that a live Set, Workout entry or Template
  /// entry names. Each branch checks only its own row's `deleted_at`: a Planned
  /// Set counts because a Workout naming the exercise must keep working, and a
  /// live entry in an archived Template counts because that Template can be
  /// restored. A deleted Workout soft-deletes its children, so it does not count.
  Future<Set<String>> _usedRetiredExerciseIds(List<String> candidateIds) async {
    // Also the fresh-install case, and `IN ()` is not valid SQL.
    if (candidateIds.isEmpty) {
      return const <String>{};
    }
    final placeholders = List<String>.filled(
      candidateIds.length,
      '?',
    ).join(', ');
    final rows = await _database.customSelect(
      'SELECT exercise_id FROM logged_sets '
      'WHERE deleted_at IS NULL AND exercise_id IN ($placeholders) '
      'UNION '
      'SELECT exercise_id FROM workout_exercises '
      'WHERE deleted_at IS NULL AND exercise_id IN ($placeholders) '
      'UNION '
      'SELECT exercise_id FROM template_exercises '
      'WHERE deleted_at IS NULL AND exercise_id IN ($placeholders)',
      variables: <Variable<Object>>[
        for (var branch = 0; branch < 3; branch += 1)
          for (final id in candidateIds) Variable<String>(id),
      ],
    ).get();
    return rows.map((row) => row.read<String>('exercise_id')).toSet();
  }

  Future<void> _insertPlatformExercise(
    SeedExercise record, {
    required DateTime? deletedAt,
    required WriteContext context,
  }) async {
    final exerciseType = ExerciseType(record.dimensions);
    const loadMode = _insertedLoadMode;
    await _database.into(_database.exercises).insert(
          ExercisesCompanion.insert(
            id: record.id,
            libraryOrigin: Value<String>(
              ExerciseLibraryOrigin.platform.name,
            ),
            name: record.name,
            dimensionIds: _encodeDimensions(exerciseType),
            loadMode: Value<String>(loadMode.name),
            recordProfile: Value<String>(
              defaultRecordProfileFor(
                type: exerciseType,
                loadMode: loadMode,
              ).name,
            ),
            defaultLoadUnit: Value<String>(
              TrainingUnit.kilogram.name,
            ),
            isUnilateral: const Value<bool>(false),
            usesRpe: const Value<bool>(false),
            categoryId: Value<String?>(record.categoryId),
            equipmentIds: Value<String>(_encodeEquipment(record.equipment)),
            focusIds: Value<String>(_encodeFocusIds(record.focusIds)),
            notes: Value<String?>(record.notes),
            updatedAt: record.updatedAt,
            deletedAt: Value<DateTime?>(deletedAt),
          ),
        );
    final after = await _requireExerciseRow(record.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exercisesTable,
      entityId: record.id,
      beforeImage: null,
      afterImage: _exerciseImage(after),
    );
  }

  /// Hides an unused Retired Exercise, a Platform row shown nowhere. The stamps
  /// are part of the comparison because a hidden row's stamp must hold even if
  /// a favorite wrote a later one: `setFavorite` stamps the current time on a
  /// Platform row, and a stamp later than `retired_at` would beat a kept row
  /// pulled from another device.
  Future<void> _hideRetiredExercise(
    ExerciseRow row,
    SeedRetiredExercise retired,
    WriteContext context,
  ) async {
    final deletedAt = row.deletedAt;
    if (deletedAt != null &&
        _sameStoredInstant(deletedAt, retired.retiredAt) &&
        _sameStoredInstant(row.updatedAt, retired.updatedAt) &&
        row.dimensionIds ==
            _encodeDimensions(ExerciseType(retired.dimensions)) &&
        _platformFieldsMatch(row, retired)) {
      return;
    }
    await _writeReconciledExercise(
      row,
      _retiredRecordCompanion(row, retired).copyWith(
        updatedAt: Value<DateTime>(retired.updatedAt),
        deletedAt: Value<DateTime?>(retired.retiredAt),
      ),
      context,
    );
  }

  /// Keeps a used Retired Exercise as the user's own, in place: the id does not
  /// change, so no Set, Workout or Template is rewritten.
  ///
  /// `updatedAt` is the record's fixed `retired_at`, never the clock, so every
  /// device computes the same stamp. A clock stamp would let a device updating
  /// later overwrite the user's rename from a device that updated first.
  ///
  /// Entries this row queued while it was a Platform row are acknowledged here.
  /// The sync guard reads the row's current origin, so from now on it would let
  /// them through, and only the kept image should go out.
  Future<void> _keepRetiredExercise(
    ExerciseRow row,
    SeedRetiredExercise retired,
    WriteContext context,
  ) async {
    await (_database.update(_database.activityLog)
          ..where(
            (entry) =>
                entry.entityTable.equals(AppDatabase.exercisesTable) &
                entry.entityId.equals(row.id) &
                entry.syncAcknowledgedAt.isNull(),
          ))
        .write(
      ActivityLogCompanion(
        syncAcknowledgedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    await _writeReconciledExercise(
      row,
      _retiredRecordCompanion(row, retired).copyWith(
        libraryOrigin: Value<String>(ExerciseLibraryOrigin.user.name),
        updatedAt: Value<DateTime>(retired.retiredAt),
        deletedAt: const Value<DateTime?>(null),
      ),
      context,
    );
  }

  /// The fields a Retired Exercise's record sets, whether it is kept or hidden.
  /// `recordProfile` follows the dimensions, so it is recalculated only when
  /// they differ, and from the row's own `loadMode`, which is never written.
  ExercisesCompanion _retiredRecordCompanion(
    ExerciseRow row,
    SeedRetiredExercise retired,
  ) {
    final type = ExerciseType(retired.dimensions);
    final dimensionIds = _encodeDimensions(type);
    return _withUnreadableFieldsRepaired(
      _seedFieldsCompanion(retired).copyWith(
        dimensionIds: Value<String>(dimensionIds),
        recordProfile: dimensionIds == row.dimensionIds
            ? const Value<String>.absent()
            : Value<String>(
                defaultRecordProfileFor(
                  type: type,
                  loadMode: _storedLoadMode(row) ?? _insertedLoadMode,
                ).name,
              ),
      ),
      row,
      retired,
    );
  }

  /// [changes] plus a value for each field of [row] no reader can parse. Valid
  /// values stay, so a bad `recordProfile` is recalculated from the row's own
  /// Exercise Type and `loadMode`. The values are what an insert would write.
  ExercisesCompanion _withUnreadableFieldsRepaired(
    ExercisesCompanion changes,
    ExerciseRow row,
    SeedExercise record,
  ) {
    final storedType = _storedExerciseType(row.dimensionIds);
    final storedLoadMode = _storedLoadMode(row);
    final writesRecordType = changes.dimensionIds.present || storedType == null;
    return changes.copyWith(
      dimensionIds: storedType == null && !changes.dimensionIds.present
          ? Value<String>(_encodeDimensions(ExerciseType(record.dimensions)))
          : null,
      loadMode:
          storedLoadMode == null ? Value<String>(_insertedLoadMode.name) : null,
      defaultLoadUnit: _isReadableLoadUnit(row)
          ? null
          : Value<String>(TrainingUnit.kilogram.name),
      recordProfile: _isReadableRecordProfile(row)
          ? null
          : Value<String>(
              defaultRecordProfileFor(
                type: writesRecordType
                    ? ExerciseType(record.dimensions)
                    : storedType,
                loadMode: storedLoadMode ?? _insertedLoadMode,
              ).name,
            ),
    );
  }

  /// The fields a seed record sets on an existing row, from either list.
  ExercisesCompanion _seedFieldsCompanion(SeedExercise record) {
    return ExercisesCompanion(
      name: Value<String>(record.name),
      categoryId: Value<String?>(record.categoryId),
      equipmentIds: Value<String>(_encodeEquipment(record.equipment)),
      focusIds: Value<String>(_encodeFocusIds(record.focusIds)),
      notes: Value<String?>(record.notes),
    );
  }

  /// The fields shared by both lists of the seed. Equipment and Focuses compare
  /// as sets, so a stored order alone never causes a write. A stored value no
  /// reader can parse counts as a difference, so the pass writes over it instead
  /// of failing on every launch and Sync Run.
  bool _platformFieldsMatch(ExerciseRow row, SeedExercise record) {
    final equipment = _storedJsonList(row.equipmentIds);
    final focuses = _storedJsonList(row.focusIds);
    if (equipment == null ||
        focuses == null ||
        _storedExerciseType(row.dimensionIds) == null ||
        _storedLoadMode(row) == null ||
        !_isReadableLoadUnit(row) ||
        !_isReadableRecordProfile(row)) {
      return false;
    }
    return row.name == record.name &&
        row.categoryId == record.categoryId &&
        row.notes == record.notes &&
        _sameStringSet(
          equipment
              .whereType<String>()
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty)
              .toSet(),
          _normalizedEquipmentIds(record.equipment).toSet(),
        ) &&
        _sameStringSet(
          focuses.whereType<String>().toSet(),
          record.focusIds.toSet(),
        );
  }

  /// Writes [changes] over [before] and appends its Activity Log entry. The
  /// after-image is read back from the stored row, so it shows a stamp as the
  /// database holds it, in whole seconds.
  Future<void> _writeReconciledExercise(
    ExerciseRow before,
    ExercisesCompanion changes,
    WriteContext context,
  ) async {
    await (_database.update(_database.exercises)
          ..where((row) => row.id.equals(before.id)))
        .write(changes);
    final after = await _requireExerciseRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exercisesTable,
      entityId: before.id,
      beforeImage: _exerciseImage(before),
      afterImage: _exerciseImage(after),
    );
  }

  Future<List<ExerciseCatalogSectionRecord>> listMergedCatalog() async {
    final categories = await _activeCategoryQuery().get();
    final exercises = await _activeExerciseQuery().get();

    return exerciseCatalogSections(
      categories.map(_exerciseCategoryFromRow).toList(growable: false),
      exercises.map(_exerciseFromRow).toList(growable: false),
    );
  }

  Future<List<ExerciseCategoryRecord>> listCategories({
    CategoryOrdering ordering = CategoryOrdering.manual,
  }) async {
    final rows = await _activeCategoryQuery(ordering: ordering).get();
    return rows.map(_exerciseCategoryFromRow).toList(growable: false);
  }

  Future<String> createCategory(
    ExerciseCategoryDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _createCategory(draft, context));
  }

  Future<void> renameCategory(
    String id, {
    required String name,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireCategoryRow(id);
      await _ensureUniqueActiveCategoryName(name, exceptId: id);
      await (_database.update(_database.exerciseCategories)
            ..where((row) => row.id.equals(id)))
          .write(
        ExerciseCategoriesCompanion(
          name: Value<String>(_normalizeCategoryNameForStorage(name)),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireCategoryRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseCategoriesTable,
        entityId: id,
        beforeImage: _exerciseCategoryImage(before),
        afterImage: _exerciseCategoryImage(after),
      );
    });
  }

  Future<void> recolorCategory(
    String id, {
    required String colorHex,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireCategoryRow(id);
      await (_database.update(_database.exerciseCategories)
            ..where((row) => row.id.equals(id)))
          .write(
        ExerciseCategoriesCompanion(
          colorHex: Value<String>(_normalizeColorHex(colorHex)),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireCategoryRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseCategoriesTable,
        entityId: id,
        beforeImage: _exerciseCategoryImage(before),
        afterImage: _exerciseCategoryImage(after),
      );
    });
  }

  Future<void> reorderCategories(
    List<String> categoryIds, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final activeRows = await _activeCategoryQuery().get();
      _requireEachActiveIdOnce(
        categoryIds,
        activeRows.map((row) => row.id),
        name: 'categoryIds',
        noun: 'category',
      );

      final beforeById = <String, ExerciseCategoryRow>{
        for (final row in activeRows) row.id: row,
      };
      for (var index = 0; index < categoryIds.length; index += 1) {
        final id = categoryIds[index];
        final before = beforeById[id]!;
        if (before.sortOrder == index) {
          continue;
        }
        await (_database.update(_database.exerciseCategories)
              ..where((row) => row.id.equals(id)))
            .write(
          ExerciseCategoriesCompanion(
            sortOrder: Value<int>(index),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireCategoryRow(id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.exerciseCategoriesTable,
          entityId: id,
          beforeImage: _exerciseCategoryImage(before),
          afterImage: _exerciseCategoryImage(after),
        );
      }
    });
  }

  Future<void> alphabetizeCategories({
    String actor = 'app',
    String? batchId,
  }) async {
    final categories = await listCategories(ordering: CategoryOrdering.name);
    await reorderCategories(
      categories.map((category) => category.id).toList(growable: false),
      actor: actor,
      batchId: batchId,
    );
  }

  Future<void> archiveCategory(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireCategoryRow(id);
      final activeMemberCount = await _activeCategoryMemberCount(id);
      if (activeMemberCount > 0) {
        throw CategoryHasActiveExercisesException(
          categoryId: id,
          activeExerciseCount: activeMemberCount,
        );
      }
      await (_database.update(_database.exerciseCategories)
            ..where((row) => row.id.equals(id)))
          .write(
        ExerciseCategoriesCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireCategoryRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseCategoriesTable,
        entityId: id,
        beforeImage: _exerciseCategoryImage(before),
        afterImage: _exerciseCategoryImage(after),
      );
    });
  }

  Stream<List<ExerciseCatalogSectionRecord>> watchMergedCatalog() {
    late final StreamSubscription<List<ExerciseCategoryRow>>
        categorySubscription;
    late final StreamSubscription<List<ExerciseRow>> exerciseSubscription;

    final controller = StreamController<List<ExerciseCatalogSectionRecord>>();
    List<ExerciseCategoryRecord>? latestCategories;
    List<ExerciseRecord>? latestExercises;

    void emitIfReady() {
      final categories = latestCategories;
      final exercises = latestExercises;
      if (categories == null || exercises == null) {
        return;
      }

      controller.add(exerciseCatalogSections(categories, exercises));
    }

    controller.onListen = () {
      categorySubscription = _activeCategoryQuery().watch().listen(
        (rows) {
          latestCategories =
              rows.map(_exerciseCategoryFromRow).toList(growable: false);
          emitIfReady();
        },
        onError: controller.addError,
      );
      exerciseSubscription = _activeExerciseQuery().watch().listen(
        (rows) {
          latestExercises = rows.map(_exerciseFromRow).toList(growable: false);
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      await categorySubscription.cancel();
      await exerciseSubscription.cancel();
    };

    return controller.stream;
  }

  SimpleSelectStatement<$ExerciseCategoriesTable, ExerciseCategoryRow>
      _activeCategoryQuery({
    CategoryOrdering ordering = CategoryOrdering.manual,
  }) {
    final query = _database.select(_database.exerciseCategories)
      ..where((row) => row.deletedAt.isNull());
    switch (ordering) {
      case CategoryOrdering.manual:
        query.orderBy([
          (row) => OrderingTerm.asc(row.sortOrder),
          (row) => OrderingTerm.asc(row.name),
        ]);
      case CategoryOrdering.name:
        query.orderBy([
          (row) => OrderingTerm.asc(row.name),
          (row) => OrderingTerm.asc(row.sortOrder),
        ]);
    }
    return query;
  }

  SimpleSelectStatement<$ExercisesTable, ExerciseRow> _activeExerciseQuery() {
    return _database.select(_database.exercises)
      ..where((row) => row.deletedAt.isNull());
  }

  Future<ExerciseCategoryRow> _requireCategoryRow(String id) async {
    final row = await (_database.select(_database.exerciseCategories)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Exercise category not found: $id.');
    }
    return row;
  }

  Future<ExerciseRow> _requireExerciseRow(String id) async {
    final row = await (_database.select(_database.exercises)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Exercise not found: $id.');
    }
    return row;
  }

  /// Applies a pulled `ExerciseCategory`/`Exercise` sync image: upserts the
  /// opaque row via `insertOnConflictUpdate` (stamping the source device +
  /// previously-synced) and appends a sync-acknowledged Activity Log entry so
  /// the overwritten value is recoverable (undo/recovery). Only
  /// User Library rows (and user customizations of a Platform exercise, i.e. a
  /// shadowing copy per) ever reach this path — the Platform Library
  /// is a deterministic bundled seed and never syncs.
  static const _syncEntityTables = <String>{
    AppDatabase.exerciseCategoriesTable,
    AppDatabase.exercisesTable,
  };

  Future<void> applySyncImage({
    required String entityTable,
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    if (!_syncEntityTables.contains(entityTable)) {
      throw ArgumentError.value(
        entityTable,
        'entityTable',
        'Unsupported catalog sync entity.',
      );
    }
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final localBeforeImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );

      switch (entityTable) {
        case AppDatabase.exerciseCategoriesTable:
          await _database
              .into(_database.exerciseCategories)
              .insertOnConflictUpdate(
                _exerciseCategorySyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.exercisesTable:
          await _database.into(_database.exercises).insertOnConflictUpdate(
                _exerciseSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
      }

      final localAfterImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );
      if (localAfterImage == null ||
          (localBeforeImage != null &&
              _activityImagesEqual(localBeforeImage, localAfterImage))) {
        return;
      }

      await _repositories._activityLogWriter.append(
        context,
        entityTable: entityTable,
        entityId: id,
        beforeImage: activityBeforeImage ?? localBeforeImage,
        afterImage: activityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  Future<String> _createCategory(
    ExerciseCategoryDraft draft,
    WriteContext context,
  ) async {
    await _ensureUniqueActiveCategoryName(draft.name);
    final activeRows = await _activeCategoryQuery().get();
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.exerciseCategories).insert(
          ExerciseCategoriesCompanion.insert(
            id: id,
            name: _normalizeCategoryNameForStorage(draft.name),
            sortOrder: _nextPosition(activeRows, (row) => row.sortOrder),
            colorHex: _normalizeColorHex(
              draft.colorHex ?? _nextCategoryColor(activeRows.length),
            ),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireCategoryRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exerciseCategoriesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _exerciseCategoryImage(after),
    );

    return id;
  }

  Future<void> _ensureUniqueActiveCategoryName(
    String name, {
    String? exceptId,
  }) async {
    final normalizedName = _normalizeCategoryName(name);
    final rows = await _activeCategoryQuery().get();
    final duplicate = rows.any(
      (row) =>
          row.id != exceptId &&
          _normalizeCategoryName(row.name) == normalizedName,
    );
    if (duplicate) {
      throw DuplicateExerciseCategoryNameException(name);
    }
  }

  Future<int> _activeCategoryMemberCount(String categoryId) async {
    final count = countAll();
    final query = _database.selectOnly(_database.exercises)
      ..addColumns([count])
      ..where(
        _database.exercises.deletedAt.isNull() &
            _database.exercises.categoryId.equals(categoryId),
      );
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }
}

class ExerciseRepository {
  const ExerciseRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> create(
    ExerciseDraft draft, {
    String actor = 'app',
    String? batchId,
  }) async {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    final row = await _database.transaction(() => _create(draft, context));
    return row.id;
  }

  Future<ExerciseRecord> createRecord(
    ExerciseDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final row = await _create(draft, context);
      return _exerciseFromRow(row);
    });
  }

  Future<void> update(
    String id,
    ExerciseDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      _ensureUserEditable(before);
      await _ensureUniqueActiveUserName(draft.name, exceptId: id);
      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          name: Value<String>(_normalizeExerciseNameForStorage(draft.name)),
          dimensionIds: Value<String>(_encodeDimensions(draft.type)),
          defaultLoadUnit: Value<String>(draft.defaultLoadUnit.name),
          loadMode: Value<String>(draft.effectiveLoadMode.name),
          recordProfile: Value<String>(draft.effectiveRecordProfile.name),
          isUnilateral: Value<bool>(draft.isUnilateral),
          usesRpe: Value<bool>(draft.usesRpe),
          categoryId: Value<String?>(draft.categoryId),
          equipmentIds: Value<String>(_encodeEquipment(draft.equipment)),
          focusIds: draft.focusIds == null
              ? const Value<String>.absent()
              : Value<String>(_encodeFocusIds(draft.focusIds!)),
          notes: Value<String?>(draft.notes),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<void> rename(
    String id, {
    required String name,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      _ensureUserEditable(before);
      await _ensureUniqueActiveUserName(name, exceptId: id);
      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          name: Value<String>(_normalizeExerciseNameForStorage(name)),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<void> softDelete(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      _ensureUserEditable(before);
      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<void> restore(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      _ensureUserEditable(before);
      if (before.deletedAt == null) {
        return;
      }
      await _ensureUniqueActiveUserName(before.name, exceptId: id);
      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: const Value<DateTime?>(null),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<void> setFavorite(
    String id, {
    required bool isFavorite,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.isFavorite == isFavorite) {
        return;
      }
      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          isFavorite: Value<bool>(isFavorite),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<String> customizePlatformExercise(
    String id, {
    ExerciseDraft? draft,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final platform = await _requireRow(id);
      if (platform.libraryOrigin != ExerciseLibraryOrigin.platform.name ||
          platform.deletedAt != null) {
        throw UnsupportedError(
          'Only active platform exercises can be customized.',
        );
      }
      final customization = draft ??
          ExerciseDraft(
            name: platform.name,
            type: _decodeDimensions(platform.dimensionIds),
            defaultLoadUnit: TrainingUnit.values.byName(
              platform.defaultLoadUnit,
            ),
            loadMode: ExerciseLoadMode.values.byName(platform.loadMode),
            recordProfile: RecordProfile.values.byName(
              platform.recordProfile,
            ),
            isUnilateral: platform.isUnilateral,
            usesRpe: platform.usesRpe,
            categoryId: platform.categoryId,
            equipment: _decodeEquipment(platform.equipmentIds),
            focusIds: _decodeFocusIds(platform.focusIds),
            notes: platform.notes,
          );
      await _ensureUniqueActiveUserName(customization.name);

      final copyId = _repositories._ids.create(context.timestamp);
      await _database.into(_database.exercises).insert(
            ExercisesCompanion.insert(
              id: copyId,
              libraryOrigin: Value<String>(ExerciseLibraryOrigin.user.name),
              name: _normalizeExerciseNameForStorage(customization.name),
              dimensionIds: _encodeDimensions(customization.type),
              defaultLoadUnit: Value<String>(
                customization.defaultLoadUnit.name,
              ),
              loadMode: Value<String>(customization.effectiveLoadMode.name),
              recordProfile: Value<String>(
                customization.effectiveRecordProfile.name,
              ),
              isUnilateral: Value<bool>(customization.isUnilateral),
              usesRpe: Value<bool>(customization.usesRpe),
              isFavorite: Value<bool>(platform.isFavorite),
              categoryId: Value<String?>(customization.categoryId),
              equipmentIds: Value<String>(
                _encodeEquipment(customization.equipment),
              ),
              focusIds: Value<String>(
                _encodeFocusIds(
                  customization.focusIds ?? _decodeFocusIds(platform.focusIds),
                ),
              ),
              notes: Value<String?>(customization.notes),
              updatedAt: context.timestamp,
            ),
          );

      final after = await _requireRow(copyId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: copyId,
        beforeImage: null,
        afterImage: _exerciseImage(after),
      );

      return copyId;
    });
  }

  Future<void> restorePlatformVersion(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      _ensureUserEditable(before);
      if (before.deletedAt != null) {
        return;
      }
      if (!await _shadowsActivePlatformExercise(before)) {
        throw UnsupportedError(
          'Only active customized exercises can restore the platform version.',
        );
      }

      await (_database.update(_database.exercises)
            ..where((row) => row.id.equals(id)))
          .write(
        ExercisesCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exercisesTable,
        entityId: id,
        beforeImage: _exerciseImage(before),
        afterImage: _exerciseImage(after),
      );
    });
  }

  Future<List<ExerciseRecord>> listActive() async {
    final query = _activeExerciseQuery();
    final rows = await query.get();
    return rows.map(_exerciseFromRow).toList(growable: false);
  }

  Future<List<ExerciseRecord>> listActiveByIds(Set<String> ids) async {
    if (ids.isEmpty) {
      return const <ExerciseRecord>[];
    }

    final rows = await _activeExerciseQuery(ids: ids).get();
    return rows.map(_exerciseFromRow).toList(growable: false);
  }

  Future<ExerciseRecord?> getById(String id) async {
    final row = await (_database.select(_database.exercises)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _exerciseFromRow(row);
  }

  Future<List<ExerciseRecord>> listArchivedUser() async {
    final rows = await (_database.select(_database.exercises)
          ..where(
            (row) =>
                row.deletedAt.isNotNull() &
                row.libraryOrigin.equals(ExerciseLibraryOrigin.user.name),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.name)]))
        .get();
    return rows.map(_exerciseFromRow).toList(growable: false);
  }

  Stream<List<ExerciseRecord>> watchActive() {
    return _activeExerciseQuery().watch().map(
          (rows) => rows.map(_exerciseFromRow).toList(growable: false),
        );
  }

  Stream<List<ExerciseRecord>> watchActiveByIds(Set<String> ids) {
    if (ids.isEmpty) {
      return Stream<List<ExerciseRecord>>.value(const <ExerciseRecord>[]);
    }

    return _activeExerciseQuery(ids: ids).watch().map(
          (rows) => rows.map(_exerciseFromRow).toList(growable: false),
        );
  }

  SimpleSelectStatement<$ExercisesTable, ExerciseRow> _activeExerciseQuery({
    Set<String>? ids,
  }) {
    return _database.select(_database.exercises)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (ids != null) {
          predicate = predicate & row.id.isIn(ids);
        }
        return predicate;
      })
      ..orderBy([(row) => OrderingTerm.asc(row.name)]);
  }

  Future<ExerciseRow> _create(
    ExerciseDraft draft,
    WriteContext context,
  ) async {
    await _ensureUniqueActiveUserName(draft.name);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.exercises).insert(
          ExercisesCompanion.insert(
            id: id,
            libraryOrigin: Value<String>(ExerciseLibraryOrigin.user.name),
            name: _normalizeExerciseNameForStorage(draft.name),
            dimensionIds: _encodeDimensions(draft.type),
            defaultLoadUnit: Value<String>(draft.defaultLoadUnit.name),
            loadMode: Value<String>(draft.effectiveLoadMode.name),
            recordProfile: Value<String>(draft.effectiveRecordProfile.name),
            isUnilateral: Value<bool>(draft.isUnilateral),
            usesRpe: Value<bool>(draft.usesRpe),
            categoryId: Value<String?>(draft.categoryId),
            equipmentIds: Value<String>(_encodeEquipment(draft.equipment)),
            focusIds: Value<String>(
              _encodeFocusIds(draft.focusIds ?? const <String>[]),
            ),
            notes: Value<String?>(draft.notes),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exercisesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _exerciseImage(after),
    );

    return after;
  }

  Future<ExerciseRow> _requireRow(String id) async {
    final row = await (_database.select(_database.exercises)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Exercise not found: $id.');
    }
    return row;
  }

  void _ensureUserEditable(ExerciseRow row) {
    if (row.libraryOrigin == ExerciseLibraryOrigin.platform.name) {
      throw UnsupportedError('Platform exercises are read-only.');
    }
  }

  Future<bool> _shadowsActivePlatformExercise(ExerciseRow row) async {
    if (row.libraryOrigin != ExerciseLibraryOrigin.user.name ||
        row.deletedAt != null) {
      return false;
    }

    final platformRows = await (_database.select(_database.exercises)
          ..where(
            (exercise) =>
                exercise.deletedAt.isNull() &
                exercise.libraryOrigin.equals(
                  ExerciseLibraryOrigin.platform.name,
                ),
          ))
        .get();
    final normalizedName = normalizeExerciseName(row.name);
    return platformRows.any(
      (platform) => normalizeExerciseName(platform.name) == normalizedName,
    );
  }

  Future<void> _ensureUniqueActiveUserName(
    String name, {
    String? exceptId,
  }) async {
    final normalizedName = normalizeExerciseName(name);
    final rows = await (_database.select(_database.exercises)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.libraryOrigin.equals(ExerciseLibraryOrigin.user.name),
          ))
        .get();

    final duplicate = rows.any(
      (row) =>
          row.id != exceptId &&
          normalizeExerciseName(row.name) == normalizedName,
    );
    if (duplicate) {
      throw DuplicateExerciseNameException(name);
    }
  }
}

class WorkoutSessionRepository {
  const WorkoutSessionRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> create(
    WorkoutSessionDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _create(draft, context));
  }

  Future<void> updateEndedAt(
    String id, {
    DateTime? endedAt,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      final normalizedEndedAt = endedAt?.toUtc();
      if (normalizedEndedAt != null &&
          normalizedEndedAt.isBefore(before.startedAt)) {
        throw ArgumentError.value(
          endedAt,
          'endedAt',
          'Workout finish time cannot be before the start time.',
        );
      }
      if (before.endedAt == normalizedEndedAt) {
        return;
      }
      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          endedAt: Value<DateTime?>(normalizedEndedAt),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  Future<List<AutoFinishedWorkoutRecord>> autoFinishStaleOpenWorkouts({
    required Duration idleThreshold,
    required DateTime now,
    DateTime? lastInteractionAt,
    String actor = 'app.autoFinish',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final normalizedNow = now.toUtc();
    final normalizedLastInteractionAt = lastInteractionAt?.toUtc();

    return _database.transaction(() async {
      final openWorkouts = await (_database.select(_database.workoutSessions)
            ..where(
              (row) =>
                  row.deletedAt.isNull() &
                  row.endedAt.isNull() &
                  row.startedAt.isSmallerOrEqualValue(normalizedNow),
            )
            ..orderBy([(row) => OrderingTerm.asc(row.startedAt)]))
          .get();

      final finished = <AutoFinishedWorkoutRecord>[];
      for (final before in openWorkouts) {
        final lastWorkoutActivityAt = await _latestWorkoutActivityAt(before);
        var effectiveLastInteractionAt = lastWorkoutActivityAt;
        if (normalizedLastInteractionAt != null &&
            !normalizedLastInteractionAt.isBefore(before.startedAt) &&
            !normalizedLastInteractionAt.isAfter(normalizedNow) &&
            normalizedLastInteractionAt.isAfter(effectiveLastInteractionAt)) {
          effectiveLastInteractionAt = normalizedLastInteractionAt;
        }

        final endedAt = effectiveLastInteractionAt.add(idleThreshold);
        if (endedAt.isAfter(normalizedNow)) {
          continue;
        }

        await (_database.update(_database.workoutSessions)
              ..where((row) => row.id.equals(before.id)))
            .write(
          WorkoutSessionsCompanion(
            endedAt: Value<DateTime?>(endedAt),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireRow(before.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.workoutSessionsTable,
          entityId: before.id,
          beforeImage: _workoutSessionImage(before),
          afterImage: _workoutSessionImage(after),
        );
        finished.add(
          AutoFinishedWorkoutRecord(
            workoutId: before.id,
            lastInteractionAt: effectiveLastInteractionAt,
            endedAt: endedAt,
          ),
        );
      }
      return finished;
    });
  }

  Future<void> updateStartedAt(
    String id, {
    required DateTime startedAt,
    required TrainingDayDate localDate,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      final normalizedStartedAt = startedAt.toUtc();
      if (before.endedAt != null &&
          before.endedAt!.isBefore(normalizedStartedAt)) {
        throw ArgumentError.value(
          startedAt,
          'startedAt',
          'Workout start time cannot be after the finish time.',
        );
      }
      if (before.startedAt == normalizedStartedAt &&
          before.localDate == localDate.storageValue) {
        return;
      }

      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          startedAt: Value<DateTime>(normalizedStartedAt),
          localDate: Value<String>(localDate.storageValue),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  Future<void> updateComment(
    String id, {
    String? comment,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final normalizedComment = _normalizeOptionalText(comment);

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.comment == normalizedComment) {
        return;
      }

      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          comment: Value<String?>(normalizedComment),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  /// Records the Focus the Workout is performed under, or clears it with
  /// null. Changing it never touches the Workout's exercises or Sets.
  Future<void> setFocus(
    String id, {
    required String? focusId,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.focusId == focusId) {
        return;
      }

      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          focusId: Value<String?>(focusId),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  Future<void> moveToTrainingDay(
    String id, {
    required TrainingDayDate localDate,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.localDate == localDate.storageValue) {
        return;
      }

      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          localDate: Value<String>(localDate.storageValue),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  Future<String> copyWorkout(
    String id, {
    required TrainingDayDate localDate,
    DateTime? now,
    String? timezone,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final source = await _requireRow(id);
      if (source.deletedAt != null) {
        throw StateError('Workout session is deleted: $id.');
      }

      final sourceWorkoutExercises = await _repositories.workoutExercises
          ._activeWorkoutExerciseQuery(workoutId: id)
          .get();
      final sourceSets =
          await _repositories.sets._activeLoggedSetQuery(workoutId: id).get();
      final copyStartedAt =
          localDate.atLocalTimeOf((now ?? DateTime.now()).toLocal()).toUtc();
      final sourceDuration = source.endedAt?.difference(source.startedAt);
      final copyEndedAt =
          sourceDuration == null ? null : copyStartedAt.add(sourceDuration);
      final copyId = _repositories._ids.create(context.timestamp);

      await _database.into(_database.workoutSessions).insert(
            WorkoutSessionsCompanion.insert(
              id: copyId,
              startedAt: copyStartedAt,
              timezone: timezone ?? source.timezone,
              localDate: Value<String>(localDate.storageValue),
              endedAt: Value<DateTime?>(copyEndedAt),
              comment: Value<String?>(source.comment),
              focusId: Value<String?>(source.focusId),
              updatedAt: context.timestamp,
            ),
          );
      final copiedWorkout = await _requireRow(copyId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: copyId,
        beforeImage: null,
        afterImage: _workoutSessionImage(copiedWorkout),
      );

      for (final sourceWorkoutExercise in sourceWorkoutExercises) {
        final copyWorkoutExerciseId =
            _repositories._ids.create(context.timestamp);
        await _database.into(_database.workoutExercises).insert(
              WorkoutExercisesCompanion.insert(
                id: copyWorkoutExerciseId,
                workoutId: copyId,
                exerciseId: sourceWorkoutExercise.exerciseId,
                position: sourceWorkoutExercise.position,
                updatedAt: context.timestamp,
              ),
            );
        final after = await _repositories.workoutExercises
            ._requireRow(copyWorkoutExerciseId);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.workoutExercisesTable,
          entityId: copyWorkoutExerciseId,
          beforeImage: null,
          afterImage: _workoutExerciseImage(after),
        );
      }

      for (final sourceSet in sourceSets) {
        final copySetId = _repositories._ids.create(context.timestamp);
        await _database.into(_database.loggedSets).insert(
              _loggedSetInsertCompanion(
                id: copySetId,
                workoutId: copyId,
                exerciseId: sourceSet.exerciseId,
                position: sourceSet.position,
                isCompleted: sourceSet.isCompleted,
                columns: _loggedSetColumnsFromRow(sourceSet),
                plannedRestAfter: sourceSet.plannedRestAfter == null
                    ? null
                    : Duration(seconds: sourceSet.plannedRestAfter!),
                performedAt: sourceSet.performedAt,
                comment: sourceSet.comment,
                side: sourceSet.side == null
                    ? null
                    : SetSide.values.byName(sourceSet.side!),
                rpe: sourceSet.rpe,
                updatedAt: context.timestamp,
              ),
            );
        final after = await _repositories.sets._requireRow(copySetId);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.loggedSetsTable,
          entityId: copySetId,
          beforeImage: null,
          afterImage: _loggedSetImage(after),
        );
      }

      return copyId;
    });
  }

  Future<String> shareSummary(String id) async {
    final workout = await _requireRow(id);
    if (workout.deletedAt != null) {
      throw StateError('Workout session is deleted: $id.');
    }

    final workoutExercises = await _repositories.workoutExercises
        ._activeWorkoutExerciseQuery(workoutId: id)
        .get();
    final sets =
        await _repositories.sets._activeLoggedSetQuery(workoutId: id).get();
    final exerciseIds = <String>{
      for (final workoutExercise in workoutExercises)
        workoutExercise.exerciseId,
      for (final set in sets) set.exerciseId,
    };
    final exerciseRows = exerciseIds.isEmpty
        ? <ExerciseRow>[]
        : await (_database.select(_database.exercises)
              ..where((row) => row.id.isIn(exerciseIds)))
            .get();
    final exercisesById = <String, ExerciseRecord>{
      for (final row in exerciseRows) row.id: _exerciseFromRow(row),
    };

    return workoutShareSummary(
      workout: _workoutSessionFromRow(workout),
      workoutExercises:
          workoutExercises.map(_workoutExerciseFromRow).toList(growable: false),
      sets: sets.map(_loggedSetFromRow).toList(growable: false),
      exercisesById: exercisesById,
    );
  }

  Future<void> softDelete(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.deletedAt != null) {
        return;
      }

      await _softDeleteWorkoutChildren(id, context);
      await (_database.update(_database.workoutSessions)
            ..where((row) => row.id.equals(id)))
          .write(
        WorkoutSessionsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutSessionsTable,
        entityId: id,
        beforeImage: _workoutSessionImage(before),
        afterImage: _workoutSessionImage(after),
      );
    });
  }

  Future<List<WorkoutSessionRecord>> listActive() async {
    final query = _activeWorkoutSessionQuery();
    final rows = await query.get();
    return rows.map(_workoutSessionFromRow).toList(growable: false);
  }

  Future<List<WorkoutSessionRecord>> listActiveByIds(Set<String> ids) async {
    if (ids.isEmpty) {
      return const <WorkoutSessionRecord>[];
    }

    final rows = await _activeWorkoutSessionQuery(ids: ids).get();
    return rows.map(_workoutSessionFromRow).toList(growable: false);
  }

  Future<WorkoutSessionRecord?> getById(String id) async {
    final row = await (_database.select(_database.workoutSessions)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _workoutSessionFromRow(row);
  }

  Future<List<WorkoutSessionRecord>> listActiveForLocalDate(
    TrainingDayDate localDate,
  ) async {
    final rows = await _activeWorkoutSessionQuery(localDate: localDate).get();
    return rows.map(_workoutSessionFromRow).toList(growable: false);
  }

  Stream<List<WorkoutSessionRecord>> watchActive() {
    return _activeWorkoutSessionQuery().watch().map(
          (rows) => rows.map(_workoutSessionFromRow).toList(growable: false),
        );
  }

  Stream<List<WorkoutSessionRecord>> watchActiveByIds(Set<String> ids) {
    if (ids.isEmpty) {
      return Stream<List<WorkoutSessionRecord>>.value(
        const <WorkoutSessionRecord>[],
      );
    }

    return _activeWorkoutSessionQuery(ids: ids).watch().map(
          (rows) => rows.map(_workoutSessionFromRow).toList(growable: false),
        );
  }

  Stream<List<WorkoutSessionRecord>> watchActiveForLocalDate(
    TrainingDayDate localDate,
  ) {
    return _activeWorkoutSessionQuery(localDate: localDate).watch().map(
          (rows) => rows.map(_workoutSessionFromRow).toList(growable: false),
        );
  }

  /// The facts the training progress core reads (docs/designs/
  /// progress-overview.md, D0-D1) for every live Workout dated [from]
  /// through [to], inclusive, Open Workouts included, by start then id.
  ///
  /// `performedSetCount` counts the Workout's Performed Sets: live and
  /// completed. A Workout materialized from a template and left untouched
  /// therefore counts 0, and the core does not treat it as a Logged Workout.
  /// `linkedTemplateId` is the template of its live Template Link. A Workout
  /// has at most one, which `template_links_workout_id_unique` enforces on
  /// this device; the latest `updated_at`, then the highest id, decides
  /// anyway, so this loader and the server's pick the same link (D1).
  Stream<List<ProgressWorkout>> watchProgressWorkoutsBetween(
    TrainingDayDate from,
    TrainingDayDate to,
  ) {
    return _database
        .customSelect(
          '''
          SELECT
            workout_sessions.id AS workout_id,
            workout_sessions.local_date AS local_date,
            workout_sessions.started_at AS started_at,
            workout_sessions.ended_at AS ended_at,
            workout_sessions.focus_id AS focus_id,
            (
              SELECT template_links.workout_template_id
              FROM template_links
              WHERE template_links.workout_id = workout_sessions.id
                AND template_links.deleted_at IS NULL
              ORDER BY template_links.updated_at DESC, template_links.id DESC
              LIMIT 1
            ) AS linked_template_id,
            (
              SELECT COUNT(*)
              FROM logged_sets
              WHERE logged_sets.workout_id = workout_sessions.id
                AND logged_sets.deleted_at IS NULL
                AND logged_sets.is_completed = 1
            ) AS performed_set_count
          FROM workout_sessions
          WHERE workout_sessions.deleted_at IS NULL
            AND workout_sessions.local_date BETWEEN ? AND ?
          ORDER BY workout_sessions.started_at, workout_sessions.id
          ''',
          variables: <Variable<Object>>[
            Variable<String>(from.storageValue),
            Variable<String>(to.storageValue),
          ],
          readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
            _database.workoutSessions,
            _database.templateLinks,
            _database.loggedSets,
          },
        )
        .watch()
        .map(
          (rows) => List<ProgressWorkout>.unmodifiable(<ProgressWorkout>[
            for (final row in rows)
              // A synced row whose date cannot be read is left out, as the
              // server's core ignores it, rather than failing every card.
              if (_parseTrainingDayDate(row.read<String>('local_date'))
                  case final localDate?)
                ProgressWorkout(
                  workoutId: row.read<String>('workout_id'),
                  localDate: localDate,
                  startedAt: row.read<DateTime>('started_at').toUtc(),
                  endedAt: row.readNullable<DateTime>('ended_at')?.toUtc(),
                  focusId: row.readNullable<String>('focus_id'),
                  linkedTemplateId:
                      row.readNullable<String>('linked_template_id'),
                  performedSetCount: row.read<int>('performed_set_count'),
                ),
          ]),
        );
  }

  SimpleSelectStatement<$WorkoutSessionsTable, WorkoutSessionRow>
      _activeWorkoutSessionQuery({
    TrainingDayDate? localDate,
    Set<String>? ids,
  }) {
    final query = _database.select(_database.workoutSessions)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (localDate != null) {
          predicate = predicate & row.localDate.equals(localDate.storageValue);
        }
        if (ids != null) {
          predicate = predicate & row.id.isIn(ids);
        }
        return predicate;
      })
      ..orderBy([(row) => OrderingTerm.asc(row.startedAt)]);
    return query;
  }

  Future<DateTime> _latestWorkoutActivityAt(WorkoutSessionRow workout) async {
    var latest = workout.updatedAt.isAfter(workout.startedAt)
        ? workout.updatedAt
        : workout.startedAt;

    void include(DateTime value) {
      if (value.isAfter(latest)) {
        latest = value;
      }
    }

    for (final row in await (_database.select(_database.workoutExercises)
          ..where((row) => row.workoutId.equals(workout.id)))
        .get()) {
      include(row.updatedAt);
    }
    for (final row in await (_database.select(_database.exerciseGroups)
          ..where((row) => row.workoutId.equals(workout.id)))
        .get()) {
      include(row.updatedAt);
    }
    for (final row in await (_database.select(_database.loggedSets)
          ..where((row) => row.workoutId.equals(workout.id)))
        .get()) {
      include(row.updatedAt);
    }
    for (final row in await (_database.select(_database.restTimers)
          ..where((row) => row.workoutId.equals(workout.id)))
        .get()) {
      include(row.updatedAt);
      include(row.deadlineAt);
    }
    for (final row in await (_database.select(_database.intervalTimers)
          ..where((row) => row.workoutId.equals(workout.id)))
        .get()) {
      include(row.updatedAt);
      include(row.deadlineAt);
    }

    return latest.toUtc();
  }

  Future<String> _create(
    WorkoutSessionDraft draft,
    WriteContext context,
  ) async {
    final id = _repositories._ids.create(context.timestamp);
    final localDate =
        draft.localDate ?? TrainingDayDate.fromDateTime(draft.startedAt);
    await _database.into(_database.workoutSessions).insert(
          WorkoutSessionsCompanion.insert(
            id: id,
            startedAt: draft.startedAt.toUtc(),
            timezone: draft.timezone,
            localDate: Value<String>(localDate.storageValue),
            endedAt: Value<DateTime?>(draft.endedAt?.toUtc()),
            comment: Value<String?>(_normalizeOptionalText(draft.comment)),
            focusId: Value<String?>(draft.focusId),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.workoutSessionsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _workoutSessionImage(after),
    );

    return id;
  }

  Future<void> _softDeleteWorkoutChildren(
    String workoutId,
    WriteContext context,
  ) async {
    final restTimers = await (_database.select(_database.restTimers)
          ..where(
            (row) => row.deletedAt.isNull() & row.workoutId.equals(workoutId),
          ))
        .get();
    for (final timer in restTimers) {
      await _repositories.restTimers._writeCanceled(timer, context);
    }

    final intervalTimers = await (_database.select(_database.intervalTimers)
          ..where(
            (row) => row.deletedAt.isNull() & row.workoutId.equals(workoutId),
          ))
        .get();
    for (final before in intervalTimers) {
      if (before.status == 'canceled') {
        continue;
      }
      await (_database.update(_database.intervalTimers)
            ..where((row) => row.id.equals(before.id)))
          .write(
        IntervalTimersCompanion(
          status: const Value<String>('canceled'),
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await (_database.select(_database.intervalTimers)
            ..where((row) => row.id.equals(before.id)))
          .getSingle();
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.intervalTimersTable,
        entityId: before.id,
        beforeImage: _intervalTimerImage(before),
        afterImage: _intervalTimerImage(after),
      );
    }

    final groups = await _repositories.exerciseGroups
        ._activeExerciseGroupQuery(workoutId: workoutId)
        .get();
    for (final group in groups) {
      await _repositories.exerciseGroups._softDeleteGroup(group.id, context);
    }

    final workoutExercises = await _repositories.workoutExercises
        ._activeWorkoutExerciseQuery(workoutId: workoutId)
        .get();
    for (final workoutExercise in workoutExercises) {
      await _softDeleteWorkoutExercise(workoutExercise, context);
    }

    final sets = await _repositories.sets
        ._activeLoggedSetQuery(workoutId: workoutId)
        .get();
    for (final set in sets) {
      await _softDeleteLoggedSet(set, context);
    }
  }

  Future<void> _softDeleteExerciseGroupMember(
    ExerciseGroupMemberRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.exerciseGroupMembers)
          ..where((row) => row.id.equals(before.id)))
        .write(
      ExerciseGroupMembersCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _repositories.exerciseGroups._requireMemberRow(
      before.id,
    );
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exerciseGroupMembersTable,
      entityId: before.id,
      beforeImage: _exerciseGroupMemberImage(before),
      afterImage: _exerciseGroupMemberImage(after),
    );
  }

  Future<void> _softDeleteExerciseGroup(
    ExerciseGroupRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.exerciseGroups)
          ..where((row) => row.id.equals(before.id)))
        .write(
      ExerciseGroupsCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _repositories.exerciseGroups._requireRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exerciseGroupsTable,
      entityId: before.id,
      beforeImage: _exerciseGroupImage(before),
      afterImage: _exerciseGroupImage(after),
    );
  }

  Future<void> _softDeleteWorkoutExercise(
    WorkoutExerciseRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.workoutExercises)
          ..where((row) => row.id.equals(before.id)))
        .write(
      WorkoutExercisesCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _repositories.workoutExercises._requireRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.workoutExercisesTable,
      entityId: before.id,
      beforeImage: _workoutExerciseImage(before),
      afterImage: _workoutExerciseImage(after),
    );
  }

  Future<void> _softDeleteLoggedSet(
    LoggedSetRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.loggedSets)
          ..where((row) => row.id.equals(before.id)))
        .write(
      LoggedSetsCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _repositories.sets._requireRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.loggedSetsTable,
      entityId: before.id,
      beforeImage: _loggedSetImage(before),
      afterImage: _loggedSetImage(after),
    );
  }

  Future<WorkoutSessionRow> _requireRow(String id) async {
    final row = await (_database.select(_database.workoutSessions)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Workout session not found: $id.');
    }
    return row;
  }
}

class PlatformFoodRepository {
  PlatformFoodRepository._(this._usdaFoodSeedSource);

  final UsdaFoodSeedSource _usdaFoodSeedSource;
  Future<UsdaFoodSeed>? _usdaFoodSeed;

  Future<UsdaFoodSeedMetadata> usdaMetadata() async {
    final seed = await _loadUsdaSeed();
    return seed.metadata;
  }

  Future<List<PlatformFoodRecord>> listUsdaFoods() async {
    final seed = await _loadUsdaSeed();
    return seed.foods;
  }

  Future<PlatformFoodRecord?> getUsdaFoodById(String id) async {
    final seed = await _loadUsdaSeed();
    for (final food in seed.foods) {
      if (food.id == id) {
        return food;
      }
    }
    return null;
  }

  Future<List<PlatformFoodRecord>> searchUsdaFoods(
    String query, {
    int limit = 50,
  }) async {
    final seed = await _loadUsdaSeed();
    return seed.foods
        .where((food) => foodNameMatchesQuery(food.name, query))
        .take(limit)
        .toList(growable: false);
  }

  Future<UsdaFoodSeed> _loadUsdaSeed() {
    return _usdaFoodSeed ??= _usdaFoodSeedSource.load();
  }
}

class NutritionRepository {
  const NutritionRepository._(this._repositories);

  final TrainingRepositories _repositories;

  /// How far back Food History counts entries and Meal History considers
  /// Meals: a Meal that started exactly this long before `now` still counts
  /// (docs/designs/unified-food-search.md § Food History,
  /// docs/designs/meal-logging.md §5). The server's twin is
  /// `FOOD_HISTORY_WINDOW_MS` in apps/server/src/food-history.ts.
  static const Duration foodHistoryWindow = Duration(days: 90);

  static const _defaultMealTypes = <_DefaultMealTypeSeed>[
    _DefaultMealTypeSeed(
      id: 'meal-type-breakfast',
      name: 'Breakfast',
      sortOrder: 0,
    ),
    _DefaultMealTypeSeed(
      id: 'meal-type-lunch',
      name: 'Lunch',
      sortOrder: 1,
    ),
    _DefaultMealTypeSeed(
      id: 'meal-type-dinner',
      name: 'Dinner',
      sortOrder: 2,
    ),
    _DefaultMealTypeSeed(
      id: 'meal-type-snack',
      name: 'Snack',
      sortOrder: 3,
    ),
  ];

  AppDatabase get _database => _repositories.database;

  Future<void> applySyncImage({
    required String entityTable,
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    if (entityTable != AppDatabase.mealsTable &&
        entityTable != AppDatabase.foodEntriesTable &&
        entityTable != AppDatabase.nutritionGoalsTable &&
        entityTable != AppDatabase.foodsTable &&
        entityTable != AppDatabase.mealTypesTable) {
      throw ArgumentError.value(
        entityTable,
        'entityTable',
        'Unsupported nutrition sync entity.',
      );
    }
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final localBeforeImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );

      switch (entityTable) {
        case AppDatabase.mealsTable:
          await _database.into(_database.meals).insertOnConflictUpdate(
                _mealSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.foodEntriesTable:
          await _database.into(_database.foodEntries).insertOnConflictUpdate(
                _foodEntrySyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.nutritionGoalsTable:
          await _database.into(_database.nutritionGoals).insertOnConflictUpdate(
                _nutritionGoalSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.foodsTable:
          await _database.into(_database.foods).insertOnConflictUpdate(
                _foodSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.mealTypesTable:
          await _database.into(_database.mealTypes).insertOnConflictUpdate(
                _mealTypeSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
      }

      final localAfterImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );
      if (localAfterImage == null ||
          (localBeforeImage != null &&
              _activityImagesEqual(localBeforeImage, localAfterImage))) {
        return;
      }

      await _repositories._activityLogWriter.append(
        context,
        entityTable: entityTable,
        entityId: id,
        beforeImage: activityBeforeImage ?? localBeforeImage,
        afterImage: activityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  /// Creates [meal] with no Food Entries (`Add foods later`) through the same
  /// target resolution as every logging write (docs/designs/meal-logging.md
  /// §3): a null time is the time of the write, a null Meal Type is proposed
  /// from it (§4), and an id that already exists, active or archived, throws
  /// [MealAlreadyExistsException] and writes nothing. Returns the Meal id.
  Future<String> createMeal(
    PendingMeal meal, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(
      () => _resolveMealTarget(NewMealTarget(meal), context),
    );
  }

  /// A fresh Meal id for a [PendingMeal], minted by the repository's id
  /// factory so a controller never touches it. The Meal screen mints one when
  /// it opens, so a second write of the same pending Meal (a double tap) is
  /// detected as [MealAlreadyExistsException].
  String newMealId() => _repositories._ids.create(DateTime.now().toUtc());

  /// Moves a Meal to [startedAt], following the Dose time edit (`_editDose`;
  /// docs/designs/meal-logging.md §1): the stored UTC offset is kept, so the
  /// new time is read where the Meal was eaten and `local_date` is derived
  /// again from it (23:50 → 00:10 moves the Meal to the next Nutrition Day).
  /// A Meal written before offsets were recorded (a null offset) freezes the
  /// offset, and its zone label, at the new instant. Setting a time makes a
  /// `date` Meal an `instant` one.
  ///
  /// Rejects an archived Meal, and runs the shared [validateMealTime] against
  /// the Meal as it will be stored: a hard reject throws; the future-time
  /// warning never blocks the write. Returns the Batch id.
  Future<String> updateMealTime(
    String mealId,
    DateTime startedAt, {
    String actor = 'app',
  }) {
    return _editMeal(mealId, actor, (before) {
      final startedAtUtc = startedAt.toUtc();
      final String timezone;
      final int timezoneOffsetMinutes;
      if (before.timezoneOffsetMinutes case final offset?) {
        // A new time on a Meal with a frozen offset corrects when it was
        // eaten WHERE it was eaten: the Meal keeps its offset and its zone
        // label, and only the local date is derived again.
        timezone = before.timezone;
        timezoneOffsetMinutes = offset;
      } else {
        // A Meal written before offsets were recorded: freeze the offset and
        // the label from the device zone at the new instant, exactly as
        // logging it would.
        final deviceZone = _deviceZoneAt(startedAt);
        timezone = deviceZone.label;
        timezoneOffsetMinutes = deviceZone.offsetMinutes;
      }
      final localDate = _nutritionDayDateAtOffset(
        startedAtUtc,
        timezoneOffsetMinutes,
      );
      return (
        input: MealTimeInput(
          startedAt: startedAtUtc,
          endedAt: before.endedAt?.toUtc(),
          mealType: before.mealType,
        ),
        changes: () => MealsCompanion(
              startedAt: Value<DateTime>(startedAtUtc),
              timezone: Value<String>(timezone),
              localDate: Value<String>(localDate.storageValue),
              timezoneOffsetMinutes: Value<int?>(timezoneOffsetMinutes),
              timePrecision: Value<String>(MealTimePrecision.instant.name),
            ),
      );
    });
  }

  /// Stores [mealTypeName] as a Meal's Meal Type label
  /// (docs/designs/meal-logging.md §3). Rejects an archived Meal, and runs the
  /// shared [validateMealTime] against the Meal as it will be stored, so an
  /// empty label is a hard reject. Returns the Batch id.
  ///
  /// This edits one Meal; [editMealType] edits a Meal Type entity.
  Future<String> updateMealType(
    String mealId,
    String mealTypeName, {
    String actor = 'app',
  }) {
    return _editMeal(
      mealId,
      actor,
      (before) => (
        input: MealTimeInput(
          startedAt: before.startedAt.toUtc(),
          endedAt: before.endedAt?.toUtc(),
          mealType: mealTypeName,
        ),
        changes: () => MealsCompanion(
              mealType:
                  Value<String>(_normalizeMealTypeForStorage(mealTypeName)),
            ),
      ),
    );
  }

  /// The one write path for an edit of a stored Meal ([updateMealTime],
  /// [updateMealType]). [build] reads the Meal as it is and returns the
  /// [MealTimeInput] the Meal will be stored as, plus the columns to change.
  /// An archived Meal is rejected; the shared [validateMealTime] runs on the
  /// input, and a hard reject throws before anything is written (the
  /// future-time warning never blocks). `changes` is called only after the
  /// validation passes, so an empty Meal Type is a [MealValidationException]
  /// and never the storage normalizer's [ArgumentError]. `updated_at` is set
  /// to the write's timestamp here, the change is recorded in the Activity
  /// Log, and the Batch id is returned.
  Future<String> _editMeal(
    String mealId,
    String actor,
    ({MealTimeInput input, MealsCompanion Function() changes}) Function(
      MealRow before,
    ) build,
  ) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireMealRow(mealId);
      if (before.deletedAt != null) {
        throw StateError('Cannot edit an archived Meal: $mealId.');
      }
      final edit = build(before);
      validateMealTime(edit.input, now: context.timestamp).throwIfRejected();

      await (_database.update(_database.meals)
            ..where((row) => row.id.equals(mealId)))
          .write(
        edit.changes().copyWith(
              updatedAt: Value<DateTime>(context.timestamp),
            ),
      );
      final after = await _requireMealRow(mealId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.mealsTable,
        entityId: mealId,
        beforeImage: _mealImage(before),
        afterImage: _mealImage(after),
      );
      return context.batchId;
    });
  }

  Future<void> ensureDefaultMealTypes({
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      for (final seed in _defaultMealTypes) {
        final existing = await _mealTypeRowById(seed.id);
        if (existing != null) {
          continue;
        }
        await _database.into(_database.mealTypes).insert(
              MealTypesCompanion.insert(
                id: seed.id,
                name: seed.name,
                sortOrder: seed.sortOrder,
                updatedAt: context.timestamp,
              ),
            );
        final after = await _requireMealTypeRow(seed.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.mealTypesTable,
          entityId: seed.id,
          beforeImage: null,
          afterImage: _mealTypeImage(after),
        );
      }
    });
  }

  Future<String> createMealType(
    MealTypeDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _createMealType(draft, context));
  }

  /// Edits a Meal Type entity (its name and sort order). Named apart from
  /// [updateMealType], which stores one Meal's Meal Type label: Dart has no
  /// overloading (docs/designs/meal-logging.md §3).
  Future<void> editMealType(
    String id,
    MealTypeDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireMealTypeRow(id);
      await _ensureUniqueActiveMealTypeName(draft.name, exceptId: id);
      await (_database.update(_database.mealTypes)
            ..where((row) => row.id.equals(id)))
          .write(_mealTypeCompanionFromDraft(draft, context.timestamp));
      final after = await _requireMealTypeRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.mealTypesTable,
        entityId: id,
        beforeImage: _mealTypeImage(before),
        afterImage: _mealTypeImage(after),
      );
    });
  }

  Future<void> archiveMealType(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireMealTypeRow(id);
      await (_database.update(_database.mealTypes)
            ..where((row) => row.id.equals(id)))
          .write(
        MealTypesCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireMealTypeRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.mealTypesTable,
        entityId: id,
        beforeImage: _mealTypeImage(before),
        afterImage: _mealTypeImage(after),
      );
    });
  }

  Future<void> reorderMealTypes(
    List<String> orderedIds, {
    String actor = 'app',
    String? batchId,
  }) async {
    await ensureDefaultMealTypes(actor: actor);
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final activeRows = await _activeMealTypeQuery().get();
      final activeIds = activeRows.map((row) => row.id).toSet();
      final orderedIdSet = orderedIds.toSet();
      if (orderedIds.length != orderedIdSet.length ||
          orderedIdSet.length != activeIds.length ||
          !activeIds.containsAll(orderedIdSet)) {
        throw ArgumentError.value(
          orderedIds,
          'orderedIds',
          'Meal Type reorder must include each active Meal Type exactly once.',
        );
      }

      final rowsById = <String, MealTypeRow>{
        for (final row in activeRows) row.id: row,
      };
      for (var index = 0; index < orderedIds.length; index += 1) {
        final id = orderedIds[index];
        final before = rowsById[id]!;
        if (before.sortOrder == index) {
          continue;
        }
        await (_database.update(_database.mealTypes)
              ..where((row) => row.id.equals(id)))
            .write(
          MealTypesCompanion(
            sortOrder: Value<int>(index),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireMealTypeRow(id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.mealTypesTable,
          entityId: id,
          beforeImage: _mealTypeImage(before),
          afterImage: _mealTypeImage(after),
        );
      }
    });
  }

  Future<MealTypeRecord?> getMealTypeById(String id) async {
    final row = await _mealTypeRowById(id);
    return row == null ? null : _mealTypeFromRow(row);
  }

  Future<List<MealTypeRecord>> listMealTypes() async {
    await ensureDefaultMealTypes();
    final rows = await _activeMealTypeQuery().get();
    return rows.map(_mealTypeFromRow).toList(growable: false);
  }

  Stream<List<MealTypeRecord>> watchMealTypes() {
    return Stream<void>.fromFuture(ensureDefaultMealTypes()).asyncExpand((_) {
      return _activeMealTypeQuery().watch();
    }).map(
      (rows) => rows.map(_mealTypeFromRow).toList(growable: false),
    );
  }

  /// Persists one nutrition `Goal` target for a goalable `Nutrient`, upserting
  /// the single active row for that nutrient so it stays a stable LWW row
  /// (UUIDv7, `updated_at`, `deleted_at`) that syncs like the other nutrition
  /// rows (NUTRITION.md §7). The row stores only the configured target — never
  /// a computed total — because totals are derived analytics. The
  /// shared two-tier validator hard-rejects an impossible target before any
  /// write (NUTRITION.md §6); writing is a local transaction that does not
  /// block on the network.
  Future<String> saveNutritionGoal(
    NutritionGoalTarget target, {
    String actor = 'app',
    String? batchId,
  }) {
    validateNutritionGoalTargets(<NutritionGoalTarget>[target])
        .throwIfRejected();
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final existing = await _activeNutritionGoalRowFor(target.nutrient);
      if (existing == null) {
        final id = _repositories._ids.create(context.timestamp);
        await _database.into(_database.nutritionGoals).insert(
              _nutritionGoalCompanionFromTarget(target, context.timestamp)
                  .copyWith(id: Value<String>(id)),
            );
        final after = await _requireNutritionGoalRow(id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.nutritionGoalsTable,
          entityId: id,
          beforeImage: null,
          afterImage: _nutritionGoalImage(after),
        );
        return id;
      }

      final before = _nutritionGoalImage(existing);
      await (_database.update(_database.nutritionGoals)
            ..where((row) => row.id.equals(existing.id)))
          .write(_nutritionGoalCompanionFromTarget(target, context.timestamp));
      final after = await _requireNutritionGoalRow(existing.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.nutritionGoalsTable,
        entityId: existing.id,
        beforeImage: before,
        afterImage: _nutritionGoalImage(after),
      );
      return existing.id;
    });
  }

  /// Clears the active nutrition `Goal` for [nutrient] with a normal LWW
  /// soft-delete (tombstone via `deleted_at`); the history survives in the
  /// Activity Log. A no-op when no active goal exists for the nutrient.
  Future<void> clearNutritionGoal(
    NutrientId nutrient, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final existing = await _activeNutritionGoalRowFor(nutrient);
      if (existing == null) {
        return;
      }
      final before = _nutritionGoalImage(existing);
      await (_database.update(_database.nutritionGoals)
            ..where((row) => row.id.equals(existing.id)))
          .write(
        NutritionGoalsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireNutritionGoalRow(existing.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.nutritionGoalsTable,
        entityId: existing.id,
        beforeImage: before,
        afterImage: _nutritionGoalImage(after),
      );
    });
  }

  Future<List<NutritionGoalRecord>> listNutritionGoals() async {
    final rows = await _activeNutritionGoalQuery().get();
    return rows.map(_nutritionGoalFromRow).toList(growable: false);
  }

  Stream<List<NutritionGoalRecord>> watchNutritionGoals() {
    return _activeNutritionGoalQuery().watch().map(
          (rows) => rows.map(_nutritionGoalFromRow).toList(growable: false),
        );
  }

  Future<NutritionGoalRecord?> getNutritionGoal(NutrientId nutrient) async {
    final row = await _activeNutritionGoalRowFor(nutrient);
    return row == null ? null : _nutritionGoalFromRow(row);
  }

  SimpleSelectStatement<$NutritionGoalsTable, NutritionGoalRow>
      _activeNutritionGoalQuery() {
    return _database.select(_database.nutritionGoals)
      ..where((row) => row.deletedAt.isNull())
      ..orderBy([(row) => OrderingTerm.asc(row.nutrientId)]);
  }

  Future<NutritionGoalRow?> _activeNutritionGoalRowFor(NutrientId nutrient) {
    return (_database.select(_database.nutritionGoals)
          ..where(
            (row) =>
                row.nutrientId.equals(nutrient.storageKey) &
                row.deletedAt.isNull(),
          ))
        .getSingleOrNull();
  }

  Future<NutritionGoalRow> _requireNutritionGoalRow(String id) async {
    final row = await (_database.select(_database.nutritionGoals)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Nutrition Goal not found: $id.');
    }
    return row;
  }

  NutritionGoalsCompanion _nutritionGoalCompanionFromTarget(
    NutritionGoalTarget target,
    DateTime timestamp,
  ) {
    return NutritionGoalsCompanion(
      nutrientId: Value<String>(target.nutrient.storageKey),
      targetValue: Value<double>(target.value),
      targetEntered: Value<String>(target.entered),
      unit: Value<String>(target.unit.name),
      updatedAt: Value<DateTime>(timestamp),
      deletedAt: const Value<DateTime?>(null),
    );
  }

  /// Logs a Quick Entry into [target] (docs/designs/meal-logging.md §3). A
  /// [NewMealTarget] creates its Meal in the same transaction and Batch, so
  /// undo and a crash both treat the Meal and its first entry as one action.
  Future<LogQuickEntryResult> logQuickEntry({
    required MealTarget target,
    required QuickFoodEntryDraft entry,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final mealId = await _resolveMealTarget(target, context);
      final created = await _createQuickEntry(
        mealId: mealId,
        draft: entry,
        context: context,
      );
      return LogQuickEntryResult(
        batchId: context.batchId,
        mealId: mealId,
        foodEntryId: created.foodEntryId,
        warnings: created.warnings,
      );
    });
  }

  Future<String> createUserFood(
    UserFoodDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _createUserFood(draft, context));
  }

  Future<String> createRecipe(
    RecipeDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _createRecipe(draft, context));
  }

  Future<String> forkUsdaFoodToUserFood(
    String usdaFoodId, {
    UserFoodForkDraft edits = const UserFoodForkDraft(),
    String actor = 'app',
    String? batchId,
  }) async {
    final source = await _repositories.platformFoods.getUsdaFoodById(
      usdaFoodId,
    );
    if (source == null) {
      throw StateError('USDA Food not found: $usdaFoodId.');
    }

    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final draft = UserFoodDraft(
      name: edits.name ?? source.name,
      nutrientsPer100: edits.nutrientsPer100 ?? source.nutrientsPer100,
      isLiquid: edits.isLiquid ?? source.isLiquid,
      servingLabel: edits.servingLabel ?? source.servingLabel,
      servingSize: edits.servingSize ?? source.servingSize,
      packageSize: edits.packageSize ?? source.packageSize,
    );

    return _database.transaction(() => _createUserFood(draft, context));
  }

  Future<void> updateUserFood(
    String id,
    UserFoodDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireFoodRow(id);
      _ensureUserFood(before);
      _ensureNotRecipe(before);
      await _ensureUniqueActiveUserFoodName(draft.name, exceptId: id);
      await (_database.update(_database.foods)
            ..where((row) => row.id.equals(id)))
          .write(_userFoodCompanionFromDraft(draft, context.timestamp));
      final after = await _requireFoodRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.foodsTable,
        entityId: id,
        beforeImage: _foodImage(before),
        afterImage: _foodImage(after),
      );
    });
  }

  Future<void> archiveUserFood(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireFoodRow(id);
      _ensureUserFood(before);
      await (_database.update(_database.foods)
            ..where((row) => row.id.equals(id)))
          .write(
        FoodsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireFoodRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.foodsTable,
        entityId: id,
        beforeImage: _foodImage(before),
        afterImage: _foodImage(after),
      );
    });
  }

  Future<LogFoodEntryResult> logFoodEntry({
    required FoodEntryDraft entry,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final created = await _createFoodEntry(
        draft: entry,
        context: context,
      );
      return LogFoodEntryResult(
        batchId: context.batchId,
        mealId: entry.mealId,
        foodEntryId: created.foodEntryId,
        warnings: created.warnings,
      );
    });
  }

  /// Logs a Food Entry snapshot into [target] (docs/designs/meal-logging.md
  /// §3). A [NewMealTarget] creates its Meal in the same transaction and
  /// Batch. The draft's `mealId` must be the target's Meal id; a mismatch
  /// throws [ArgumentError] before anything is written.
  Future<LogFoodEntryResult> logFoodEntrySnapshot({
    required MealTarget target,
    required FoodEntrySnapshotDraft entry,
    String actor = 'app',
  }) {
    _requireEntryInTarget(entry.mealId, target);
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      await _resolveMealTarget(target, context);
      final created = await _createFoodEntrySnapshot(
        draft: entry,
        context: context,
      );
      return LogFoodEntryResult(
        batchId: context.batchId,
        mealId: entry.mealId,
        foodEntryId: created.foodEntryId,
        warnings: created.warnings,
      );
    });
  }

  /// Logs a source Meal again (`Your meals`; docs/designs/meal-logging.md
  /// §3): copies [sourceMealId]'s active Food Entries, in position order, into
  /// [target], all in one transaction and one Batch, so a crash leaves all of
  /// the copy or none of it and one undo removes it.
  ///
  /// The copy rule, per source entry:
  /// - a Food Entry of a User Food that is still active, whose Portion unit
  ///   is still allowed for that Food, is re-read through the `logFoodEntry`
  ///   path, so the user's own edits to the Food apply;
  /// - every other Food-backed entry (USDA, Open Food Facts, an imported
  ///   observation, an archived User Food, a Portion no longer allowed)
  ///   copies its stored snapshot through the `logFoodEntrySnapshot` path;
  /// - a Quick Entry is copied as a Quick Entry;
  /// - import keys (`import_source`, `import_external_id`,
  ///   `import_provider`) are never copied, so a later re-import can't treat
  ///   the copies as already imported;
  /// - the copies take the target Meal's time (Food Entries carry none).
  ///
  /// A missing or archived source Meal throws [StateError]; an archived
  /// [ExistingMealTarget] is rejected as for any write.
  Future<LogMealAgainResult> logMealAgain(
    String sourceMealId,
    MealTarget target, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final source = await (_database.select(_database.meals)
            ..where((row) => row.id.equals(sourceMealId)))
          .getSingleOrNull();
      if (source == null) {
        throw StateError('Meal not found: $sourceMealId.');
      }
      if (source.deletedAt != null) {
        throw StateError('Cannot log an archived Meal again: $sourceMealId.');
      }
      // Read before the target resolves, so logging a Meal again into itself
      // copies only what it held.
      final sourceEntries = await _activeFoodEntryQuery(
        mealIds: <String>{sourceMealId},
      ).get();
      final mealId = await _resolveMealTarget(target, context);

      final foodEntryIds = <String>[];
      final warnings = <NutrientValidationIssue>[];
      for (final row in sourceEntries) {
        final sourceEntry = _foodEntryFromRow(row);
        final _CreatedFoodEntry created;
        if (sourceEntry.kind == FoodEntryKind.quickEntry) {
          created = await _createQuickEntry(
            mealId: mealId,
            draft: QuickFoodEntryDraft(
              name: sourceEntry.name,
              nutrients: sourceEntry.nutrients,
            ),
            context: context,
          );
        } else {
          final portion = sourceEntry.portion;
          if (portion == null) {
            throw StateError(
              'Food Entry is missing a Portion: ${sourceEntry.id}.',
            );
          }
          final userFood = await _reReadableUserFood(sourceEntry, portion);
          created = await _createFoodEntrySnapshot(
            draft: userFood != null
                ? _userFoodEntryDraft(
                    userFood,
                    mealId: mealId,
                    portion: portion,
                  )
                : FoodEntrySnapshotDraft(
                    mealId: mealId,
                    foodId: sourceEntry.foodId,
                    name: sourceEntry.name,
                    foodSource: sourceEntry.foodSource ?? FoodSource.user,
                    // A Food-backed entry stores its per-100 snapshot.
                    nutrientsPer100: sourceEntry.nutrients,
                    isLiquid: sourceEntry.isLiquid ?? false,
                    portion: portion,
                    servingLabel: sourceEntry.servingLabel,
                    servingSize: sourceEntry.servingSize,
                    packageSize: sourceEntry.packageSize,
                    reviewFlags: sourceEntry.reviewFlags,
                  ),
            context: context,
          );
        }
        foodEntryIds.add(created.foodEntryId);
        warnings.addAll(created.warnings);
      }

      return LogMealAgainResult(
        batchId: context.batchId,
        mealId: mealId,
        foodEntryIds: foodEntryIds,
        warnings: warnings,
      );
    });
  }

  /// The User Food Log again re-reads [entry] from, or null when the entry
  /// is copied as its stored snapshot instead: the Food must be a User Food
  /// that is still active, and [portion]'s unit must still be among the
  /// Food's allowed Portion units (docs/designs/meal-logging.md §3).
  Future<UserFoodRecord?> _reReadableUserFood(
    FoodEntryRecord entry,
    Portion portion,
  ) async {
    final foodId = entry.foodId;
    if (foodId == null || entry.foodSource != FoodSource.user) {
      return null;
    }
    final food = await (_database.select(_database.foods)
          ..where((row) => row.id.equals(foodId)))
        .getSingleOrNull();
    if (food == null ||
        food.deletedAt != null ||
        food.foodSource != FoodSource.user.name) {
      return null;
    }
    final userFood = _userFoodFromRow(food);
    return userFood.availablePortionUnits.contains(portion.unit)
        ? userFood
        : null;
  }

  /// Throws [ArgumentError] when an entry draft names a different Meal than
  /// the [target] it is written into.
  void _requireEntryInTarget(String entryMealId, MealTarget target) {
    if (entryMealId != target.mealId) {
      throw ArgumentError.value(
        entryMealId,
        'entry.mealId',
        'The entry draft names a different Meal than its target '
            '(${target.mealId}).',
      );
    }
  }

  /// The one resolver for every write that takes a [MealTarget]
  /// (docs/designs/meal-logging.md §3), run inside the write's transaction
  /// with its [WriteContext], so a created Meal joins the write's Batch.
  ///
  /// - [ExistingMealTarget]: the Meal must exist and not be archived.
  /// - [NewMealTarget]: an id that already exists, active or archived, throws
  ///   [MealAlreadyExistsException] before anything is written (a double
  ///   tap). A null time resolves to the time of the write, and a null Meal
  ///   Type to the proposal at that time, read at the offset the Meal will
  ///   freeze (§4); the proposal is stored, never recomputed.
  ///
  /// Returns the Meal id.
  Future<String> _resolveMealTarget(
    MealTarget target,
    WriteContext context,
  ) async {
    switch (target) {
      case ExistingMealTarget(:final mealId):
        final meal = await _requireMealRow(mealId);
        if (meal.deletedAt != null) {
          throw StateError(
            'Cannot add a Food Entry to an archived Meal: $mealId.',
          );
        }
        return mealId;
      case NewMealTarget(:final meal):
        final existing = await (_database.select(_database.meals)
              ..where((row) => row.id.equals(meal.id)))
            .getSingleOrNull();
        if (existing != null) {
          throw MealAlreadyExistsException(meal.id);
        }
        final startedAt = meal.startedAt ?? context.timestamp;
        final mealTypeName = meal.mealTypeName ??
            proposeMealType(
              clockAtOffset(
                startedAt,
                _deviceZoneAt(startedAt).offsetMinutes,
              ),
              (await _activeMealTypeQuery().get())
                  .map(_mealTypeFromRow)
                  .toList(growable: false),
            );
        return _createMeal(
          MealDraft(mealType: mealTypeName, startedAt: startedAt),
          context,
          id: meal.id,
        );
    }
  }

  /// Lands a provider-neutral [NutritionImportBatch] at the edge as ONE
  /// reversible Activity Log batch (NUTRITION.md §9; INTEGRATIONS.md §7):
  ///
  /// - **Edge-only consent gate**: [consentCheck] is consulted first; if it
  ///   resolves false the importer throws
  ///   [NutritionImportConsentRequiredException] and lands NOTHING (§2
  ///   placement rule). No hosted-service path calls this.
  /// - **Idempotent by `(source, externalId)`**: a row already imported under
  ///   the same key is updated in place (last-import-wins), never duplicated.
  /// - **Merge-only Meal placement** (meal-logging.md §7): an updated entry
  ///   stays in the Meal that holds it and is reported in `mealIds`; only a
  ///   created entry looks for a Meal, through [_findOrCreateImportMeal],
  ///   which never reuses a Meal the user created or added a food to. A batch
  ///   that only updates entries creates no Meal.
  /// - **Tombstone-respecting**: a previously-deleted imported entry is NOT
  ///   resurrected on re-import.
  /// - **Read-only observations**: entries land with [importSource] set so the
  ///   read model marks them immutable; never auto-creates a User Food.
  /// - **Shared validator (no rule change)**: each mapped entry runs through
  ///   [validateFoodEntryNutrition]; a hard-reject drops that row while the
  ///   rest of the batch lands; soft-warns persist as non-blocking review
  ///   flags on the entry (NUTRITION.md §6).
  /// - **Local-first**: a single transaction, no network.
  Future<NutritionImportResult> importNutritionBatch({
    required NutritionImportBatch batch,
    required String provider,
    required Future<bool> Function() consentCheck,
    String actor = 'import',
  }) async {
    if (!await consentCheck()) {
      throw const NutritionImportConsentRequiredException();
    }

    // Cross-cutting provenance rule (NUTRITION.md §9): resolve the provider to
    // its specific `Food Source` where recognised, else the generic `Imported`
    // origin PRESERVING the exact provider string (INTEGRATIONS.md §6). This is
    // the single resolution seam every importer obeys.
    final resolution = resolveImportedFoodSource(provider);
    final foodSource = resolution.foodSource;
    final importSource = resolution.importSource;
    final importProvider = resolution.preservedProvider;

    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final landedMealIds = <String>[];
      final landedEntryIds = <String>[];
      var importedCount = 0;
      var updatedCount = 0;
      var skippedTombstoned = 0;
      var rejectedCount = 0;
      var reviewFlagCount = 0;

      for (final importMeal in batch.meals) {
        if (importMeal.entries.isEmpty) {
          continue;
        }

        String? mealId;
        for (final importEntry in importMeal.entries) {
          // Idempotency: find any prior row (active OR tombstoned) for this
          // (source, externalId) key.
          final existing = await _foodEntryByImportKey(
            importSource: importSource,
            importExternalId: importEntry.externalId,
          );
          if (existing != null && existing.deletedAt != null) {
            // Tombstone-respecting: never resurrect a deleted imported entry.
            skippedTombstoned += 1;
            continue;
          }

          // Validate the resolved (scaled) vector through the SHARED validator.
          final resolvedBaseQuantity = resolvePortionBaseQuantity(
            importEntry.portion,
            servingSize: importEntry.servingSize,
            packageSize: importEntry.packageSize,
          );
          final validation = validateFoodEntryNutrition(
            nutrients:
                importEntry.nutrientsPer100.scale(resolvedBaseQuantity / 100),
            resolvedBaseQuantity: resolvedBaseQuantity,
          );
          if (!validation.accepted) {
            // Hard-reject caps drop this row; the rest of the batch still lands.
            rejectedCount += 1;
            continue;
          }
          final reviewFlags = validation.warnings
              .map(NutritionReviewFlag.fromValidationIssue)
              .toList(growable: false);
          reviewFlagCount += reviewFlags.length;

          if (existing != null) {
            // An updated entry stays in the Meal that holds it: re-import
            // never moves a Food Entry out of a Meal the user edited, and a
            // row that only updates creates no Meal (meal-logging.md §7).
            if (!landedMealIds.contains(existing.mealId)) {
              landedMealIds.add(existing.mealId);
            }
            await _updateImportedFoodEntry(
              existing: existing,
              importEntry: importEntry,
              foodSource: foodSource,
              importSource: importSource,
              importProvider: importProvider,
              reviewFlags: reviewFlags,
              context: context,
            );
            updatedCount += 1;
            landedEntryIds.add(existing.id);
          } else {
            // Find or create the grouping Meal lazily, only once a new row
            // will actually land.
            final targetMealId =
                mealId ??= await _findOrCreateImportMeal(importMeal, context);
            if (!landedMealIds.contains(targetMealId)) {
              landedMealIds.add(targetMealId);
            }
            final created = await _createFoodEntrySnapshot(
              draft: FoodEntrySnapshotDraft(
                mealId: targetMealId,
                foodId: null,
                name: importEntry.name,
                foodSource: foodSource,
                nutrientsPer100: importEntry.nutrientsPer100,
                isLiquid: importEntry.isLiquid,
                servingLabel: importEntry.servingLabel,
                servingSize: importEntry.servingSize,
                packageSize: importEntry.packageSize,
                portion: importEntry.portion,
                importSource: importSource,
                importExternalId: importEntry.externalId,
                importProvider: importProvider,
                reviewFlags: reviewFlags,
              ),
              context: context,
            );
            importedCount += 1;
            landedEntryIds.add(created.foodEntryId);
          }
        }
      }

      return NutritionImportResult(
        batchId: context.batchId,
        mealIds: List<String>.unmodifiable(landedMealIds),
        foodEntryIds: List<String>.unmodifiable(landedEntryIds),
        importedCount: importedCount,
        updatedCount: updatedCount,
        skippedTombstoned: skippedTombstoned,
        rejectedCount: rejectedCount,
        reviewFlagCount: reviewFlagCount,
      );
    });
  }

  Future<FoodEntryRow?> _foodEntryByImportKey({
    required String importSource,
    required String importExternalId,
  }) {
    return (_database.select(_database.foodEntries)
          ..where(
            (row) =>
                row.importSource.equals(importSource) &
                row.importExternalId.equals(importExternalId),
          )
          ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Picks the Meal a newly imported Food Entry lands in. Called only when
  /// the import creates a Food Entry; an updated entry stays where it is.
  ///
  /// Candidates are the active Meals on [NutritionImportMeal.localDate] with
  /// the stored (normalized) Meal Type, ordered by `started_at`, then `id`.
  /// The first one that holds at least one active Food Entry, all of them
  /// carrying an `import_source` (from any source), is reused. A Meal the user
  /// created, or added a food to, is never reused, so an import only ever
  /// adds rows next to other imported rows (merge-only; meal-logging.md §7).
  /// Otherwise a new Meal is created with the import's time precision.
  Future<String> _findOrCreateImportMeal(
    NutritionImportMeal importMeal,
    WriteContext context,
  ) async {
    final mealTypeForStorage =
        _normalizeMealTypeForStorage(importMeal.mealType);
    final candidates = await (_activeMealQuery(
      localDate: importMeal.localDate,
    )..where((row) => row.mealType.equals(mealTypeForStorage)))
        .get();
    if (candidates.isNotEmpty) {
      // One read for every candidate's active entries. The query is skipped
      // with no candidates: an empty `mealIds` reads every active entry.
      final entriesByMeal = <String, List<FoodEntryRow>>{};
      for (final row in await _activeFoodEntryQuery(
        mealIds: candidates.map((candidate) => candidate.id),
      ).get()) {
        (entriesByMeal[row.mealId] ??= <FoodEntryRow>[]).add(row);
      }
      for (final candidate in candidates) {
        final activeEntries = entriesByMeal[candidate.id];
        if (activeEntries != null &&
            activeEntries.every((row) => row.importSource != null)) {
          return candidate.id;
        }
      }
    }
    return _createMeal(
      MealDraft(
        mealType: importMeal.mealType,
        startedAt: importMeal.startedAt,
        timePrecision: importMeal.timePrecision,
      ),
      context,
    );
  }

  /// Rewrites an already-imported Food Entry from its re-imported row
  /// (last-import-wins). It never writes `mealId`: the entry stays in the
  /// Meal that holds it, even one the user edited (meal-logging.md §7).
  Future<void> _updateImportedFoodEntry({
    required FoodEntryRow existing,
    required NutritionImportFoodEntry importEntry,
    required FoodSource foodSource,
    required String importSource,
    required String? importProvider,
    required List<NutritionReviewFlag> reviewFlags,
    required WriteContext context,
  }) async {
    final normalizedServing = _normalizeServing(
      label: importEntry.servingLabel,
      size: importEntry.servingSize,
    );
    final normalizedPackageSize = _normalizeOptionalPositive(
      importEntry.packageSize,
      'packageSize',
    );
    final before = existing;
    await (_database.update(_database.foodEntries)
          ..where((row) => row.id.equals(existing.id)))
        .write(
      FoodEntriesCompanion(
        entryKind: Value<String>(FoodEntryKind.food.name),
        name: Value<String>(
          _normalizeFoodEntryNameForStorage(importEntry.name),
        ),
        nutrientValuesJson:
            Value<String>(importEntry.nutrientsPer100.toJsonString()),
        foodId: const Value<String?>(null),
        portionJson: Value<String?>(importEntry.portion.toJsonString()),
        foodSource: Value<String?>(foodSource.name),
        isLiquid: Value<bool?>(importEntry.isLiquid),
        servingLabel: Value<String?>(normalizedServing.label),
        servingSize: Value<double?>(normalizedServing.size),
        packageSize: Value<double?>(normalizedPackageSize),
        importSource: Value<String?>(importSource),
        importExternalId: Value<String?>(importEntry.externalId),
        importProvider: Value<String?>(importProvider),
        reviewFlagsJson: Value<String?>(
          reviewFlags.isEmpty ? null : NutritionReviewFlag.encode(reviewFlags),
        ),
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: const Value<DateTime?>(null),
      ),
    );
    final after = await _requireFoodEntryRow(existing.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodEntriesTable,
      entityId: existing.id,
      beforeImage: _foodEntryImage(before),
      afterImage: _foodEntryImage(after),
    );
  }

  /// Edits a manually-authored `Food Entry`'s [portion] in place.
  ///
  /// An **imported** `Food Entry` is a read-only immutable observation
  /// (NUTRITION.md §7, mirroring `Reading` editability per): this
  /// method throws [ImportedEntryImmutableException] and the user must instead
  /// delete it and add a manual entry. Re-importing refreshes the observation
  /// idempotently — it is never an in-place edit. This is the immutability seam
  /// that nutrition edit UIs (and) consult.
  Future<LogFoodEntryResult> updateFoodEntryPortion({
    required String id,
    required Portion portion,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireFoodEntryRow(id);
      if (before.deletedAt != null) {
        throw StateError('Food Entry is deleted: $id.');
      }
      if (before.importSource != null) {
        // Imported entries are immutable — never edited in place.
        throw ImportedEntryImmutableException(id);
      }
      if (before.entryKind != FoodEntryKind.food.name) {
        throw StateError('Only a Food-backed entry has an editable Portion.');
      }

      final normalizedServing = _normalizeServing(
        label: before.servingLabel,
        size: before.servingSize,
      );
      final normalizedPackageSize = _normalizeOptionalPositive(
        before.packageSize,
        'packageSize',
      );
      _requireAllowedPortion(
        isLiquid: before.isLiquid ?? false,
        servingLabel: normalizedServing.label,
        servingSize: normalizedServing.size,
        packageSize: normalizedPackageSize,
        portion: portion,
      );
      final nutrientsPer100 =
          NutrientVector.fromJsonString(before.nutrientValuesJson);
      final resolvedBaseQuantity = resolvePortionBaseQuantity(
        portion,
        servingSize: normalizedServing.size,
        packageSize: normalizedPackageSize,
      );
      final validation = validateFoodEntryNutrition(
        nutrients: nutrientsPer100.scale(resolvedBaseQuantity / 100),
        resolvedBaseQuantity: resolvedBaseQuantity,
      );
      validation.throwIfRejected();

      await (_database.update(_database.foodEntries)
            ..where((row) => row.id.equals(id)))
          .write(
        FoodEntriesCompanion(
          portionJson: Value<String?>(portion.toJsonString()),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireFoodEntryRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.foodEntriesTable,
        entityId: id,
        beforeImage: _foodEntryImage(before),
        afterImage: _foodEntryImage(after),
      );

      return LogFoodEntryResult(
        batchId: context.batchId,
        mealId: after.mealId,
        foodEntryId: id,
        warnings: validation.warnings,
      );
    });
  }

  Future<String> deleteMeal(
    String id, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final beforeMeal = await _requireMealRow(id);
      if (beforeMeal.deletedAt != null) {
        throw StateError('Meal is deleted: $id.');
      }

      final activeEntries = await _activeFoodEntryQuery(
        mealIds: <String>{id},
      ).get();
      for (final beforeEntry in activeEntries) {
        await _deleteFoodEntryRow(beforeEntry, context);
      }

      await (_database.update(_database.meals)
            ..where((row) => row.id.equals(id)))
          .write(
        MealsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final afterMeal = await _requireMealRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.mealsTable,
        entityId: id,
        beforeImage: _mealImage(beforeMeal),
        afterImage: _mealImage(afterMeal),
      );

      return context.batchId;
    });
  }

  Future<String> deleteFoodEntry(
    String id, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireFoodEntryRow(id);
      if (before.deletedAt != null) {
        throw StateError('Food Entry is deleted: $id.');
      }
      await _deleteFoodEntryRow(before, context);
      return context.batchId;
    });
  }

  Future<MealRecord?> getMealById(String id) async {
    final row = await (_database.select(_database.meals)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _mealFromRow(row);
  }

  Future<UserFoodRecord?> getUserFoodById(String id) async {
    final row = await (_database.select(_database.foods)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _userFoodFromRow(row);
  }

  Future<FoodEntryRecord?> getFoodEntryById(String id) async {
    final row = await (_database.select(_database.foodEntries)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _foodEntryFromRow(row);
  }

  Future<List<UserFoodRecord>> listActiveUserFoods() async {
    final rows = await _activeFoodQuery().get();
    return rows.map(_userFoodFromRow).toList(growable: false);
  }

  Future<List<UserFoodRecord>> searchActiveUserFoods(
    String query, {
    int limit = 50,
  }) async {
    if (limit <= 0) {
      return const <UserFoodRecord>[];
    }

    final searchTerms = _foodSearchTerms(query);
    final foodQuery = _activeFoodQuery();
    if (searchTerms.isNotEmpty) {
      foodQuery.where((row) {
        Expression<bool>? predicate;
        for (final term in searchTerms) {
          final termPredicate = row.name.like(
            '%${_escapeSqlLikeTerm(term)}%',
            escapeChar: '\\',
          );
          predicate =
              predicate == null ? termPredicate : predicate & termPredicate;
        }
        return predicate!;
      });
    }
    foodQuery.limit(limit);

    final rows = await foodQuery.get();
    return rows
        .where((row) => foodNameMatchesQuery(row.name, query))
        .map(_userFoodFromRow)
        .toList(growable: false);
  }

  Future<List<PortionUnit>> availablePortionUnits(String foodId) async {
    final food = await _requireFoodRow(foodId);
    if (food.deletedAt != null) {
      return const <PortionUnit>[];
    }
    return _userFoodFromRow(food).availablePortionUnits;
  }

  Future<List<FoodEntryRecord>> listActiveEntriesForMeal(String mealId) async {
    final rows = await _activeFoodEntryQuery(mealIds: <String>{mealId}).get();
    return rows.map(_foodEntryFromRow).toList(growable: false);
  }

  /// The user's **Food History**, in Food History order
  /// (docs/designs/unified-food-search.md § Food History). Computed on each
  /// call and never stored: it is an ordering signal for the add-food
  /// picker, and a Food's facts come from the current Food, not from here.
  ///
  /// One record per (Food Source, Food id) over the active `food` entries
  /// with a Food and a liquid flag, in active Meals. Ordered by the number of
  /// entries whose Meal started in the 90 days before [now] (an entry exactly
  /// 90 days back counts), then by the latest Meal start, then by the latest
  /// entry's position in its Meal, then Food Source name, then Food id. The
  /// golden vectors `m37-food-history.json` pin this order against the
  /// server's `buildFoodHistory`. Times compare in whole seconds, as Drift
  /// stores them; the server rounds down to seconds to agree.
  ///
  /// Entries of an archived User Food are left out: archiving is the
  /// user-facing delete, and the picker logs through [logFoodEntrySnapshot],
  /// which does not check archive state, so an archived Food listed here
  /// would log without complaint. Its entries themselves are kept. A User
  /// Food entry whose Foods row has not arrived yet still counts.
  Future<List<FoodHistoryRecord>> listFoodHistory({DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).subtract(foodHistoryWindow);
    final rows = await _database.customSelect(
      '''
      WITH active AS (
        SELECT e.food_source, e.food_id, m.started_at, e.updated_at, e.id,
               e.position, e.portion_json
        FROM food_entries e
        JOIN meals m ON m.id = e.meal_id
        LEFT JOIN foods f ON e.food_source = 'user' AND f.id = e.food_id
        WHERE e.deleted_at IS NULL AND m.deleted_at IS NULL
          AND e.entry_kind = 'food' AND e.food_id IS NOT NULL
          AND e.food_source IS NOT NULL AND e.is_liquid IS NOT NULL
          AND f.deleted_at IS NULL
      ), ranked AS (
        SELECT *,
          ROW_NUMBER() OVER (PARTITION BY food_source, food_id
            ORDER BY started_at DESC, updated_at DESC, id DESC) AS latest_rank,
          ROW_NUMBER() OVER (PARTITION BY food_source, food_id
            ORDER BY portion_json IS NULL, started_at DESC, updated_at DESC,
              id DESC) AS portion_rank
        FROM active
      )
      SELECT food_source, food_id,
        SUM(CASE WHEN started_at >= ?1 THEN 1 ELSE 0 END) AS recent_count,
        MAX(started_at) AS last_logged_at,
        MAX(CASE WHEN latest_rank = 1 THEN id END) AS latest_entry_id,
        MAX(CASE WHEN latest_rank = 1 THEN position END) AS latest_position,
        MAX(CASE WHEN portion_rank = 1 THEN portion_json END)
          AS last_portion_json
      FROM ranked
      GROUP BY food_source, food_id
      ORDER BY recent_count DESC, last_logged_at DESC, latest_position ASC,
        food_source ASC, food_id ASC
      ''',
      variables: [Variable<DateTime>(cutoff)],
      readsFrom: {_database.foodEntries, _database.meals, _database.foods},
    ).get();
    return [
      for (final row in rows)
        FoodHistoryRecord(
          foodSource: FoodSource.values.byName(row.read<String>('food_source')),
          foodId: row.read<String>('food_id'),
          recentCount: row.read<int>('recent_count'),
          lastLoggedAt: row.read<DateTime>('last_logged_at').toUtc(),
          latestPosition: row.read<int>('latest_position'),
          latestEntryId: row.read<String>('latest_entry_id'),
          lastPortion: switch (row.readNullable<String>('last_portion_json')) {
            final json? => Portion.fromJsonString(json),
            null => null,
          },
        ),
    ];
  }

  /// The user's **Meal History**: the distinct meals they repeat, in Meal
  /// History order (docs/designs/meal-logging.md §5). Computed on each call
  /// and never stored or synced; the Meal screen's Your meals reads it once
  /// when it opens.
  ///
  /// The rows considered are the active `food` entries with a Food Source, a
  /// Food id and a liquid flag, leaving out entries of archived User Foods,
  /// in active Meals with `time_precision = 'instant'` that started at or
  /// after [now] minus [foodHistoryWindow] (a Meal exactly 90 days back
  /// counts). A Meal qualifies when those rows hold two or more distinct
  /// Foods; Quick Entries don't count toward its identity and don't stop it
  /// qualifying. Its identity is the canonical string: the distinct
  /// `food_source:food_id` keys in ordinal (byte) order, joined with `|`, so
  /// Portions don't count.
  ///
  /// One record per identity: its Foods in canonical order, each named as
  /// its first entry (lowest position, then id) in the most recent Meal with
  /// that identity (latest start, then greatest Meal id), which is also
  /// `lastMealId`; and the count of qualifying Meals. Ordered by count
  /// descending, then the latest start descending, then the canonical string
  /// ascending, and capped at [limit]. The golden vectors
  /// `m38-meal-history.json` pin this against the server's
  /// `buildMealHistory`. Times compare in whole seconds, as Drift stores
  /// them.
  ///
  /// One query. `group_concat(... ORDER BY ...)` needs SQLite 3.44 or later;
  /// the bundled library is newer, and meal_history_golden_test.dart asserts
  /// it. `DISTINCT` can't take a separator, so the distinct keys come from
  /// their own CTE first.
  Future<List<MealHistoryRecord>> listMealHistory({
    DateTime? now,
    int limit = 20,
  }) async {
    if (limit <= 0) {
      return const <MealHistoryRecord>[];
    }
    final cutoff = (now ?? DateTime.now()).subtract(foodHistoryWindow);
    final rows = await _database.customSelect(
      '''
      WITH considered AS (
        SELECT m.id AS meal_id, m.started_at, e.id AS entry_id, e.position,
               e.name, e.food_source, e.food_id,
               e.food_source || ':' || e.food_id AS food_key
        FROM food_entries e
        JOIN meals m ON m.id = e.meal_id
        LEFT JOIN foods f ON e.food_source = 'user' AND f.id = e.food_id
        WHERE e.deleted_at IS NULL AND m.deleted_at IS NULL
          AND e.entry_kind = 'food' AND e.food_id IS NOT NULL
          AND e.food_source IS NOT NULL AND e.is_liquid IS NOT NULL
          AND f.deleted_at IS NULL
          AND m.time_precision = 'instant' AND m.started_at >= ?1
      ), meal_keys AS (
        SELECT DISTINCT meal_id, started_at, food_key FROM considered
      ), meal_identities AS (
        SELECT meal_id, started_at,
          group_concat(food_key, '|' ORDER BY food_key) AS identity
        FROM meal_keys
        GROUP BY meal_id, started_at
        HAVING COUNT(*) >= 2
      ), ranked AS (
        SELECT meal_id, started_at, identity,
          COUNT(*) OVER (PARTITION BY identity) AS meal_count,
          ROW_NUMBER() OVER (PARTITION BY identity
            ORDER BY started_at DESC, meal_id DESC) AS latest_rank
        FROM meal_identities
      ), latest AS (
        SELECT meal_id, started_at, identity, meal_count
        FROM ranked
        WHERE latest_rank = 1
        ORDER BY meal_count DESC, started_at DESC, identity ASC
        LIMIT ?2
      ), named AS (
        SELECT c.meal_id, c.food_source, c.food_id, c.food_key, c.name,
          ROW_NUMBER() OVER (PARTITION BY c.meal_id, c.food_key
            ORDER BY c.position ASC, c.entry_id ASC) AS name_rank
        FROM considered c
        JOIN latest l ON l.meal_id = c.meal_id
      )
      SELECT l.meal_id, l.started_at, l.identity, l.meal_count,
        n.food_source, n.food_id, n.name
      FROM latest l
      JOIN named n ON n.meal_id = l.meal_id AND n.name_rank = 1
      ORDER BY l.meal_count DESC, l.started_at DESC, l.identity ASC,
        n.food_key ASC
      ''',
      variables: [Variable<DateTime>(cutoff), Variable<int>(limit)],
      readsFrom: {_database.foodEntries, _database.meals, _database.foods},
    ).get();

    // One row per Food. Each Meal's rows are adjacent, in item order, and a
    // map keeps insertion order.
    final byMeal = <String, (QueryRow, List<MealHistoryFood>)>{};
    for (final row in rows) {
      final (_, foods) = byMeal.putIfAbsent(
        row.read<String>('meal_id'),
        () => (row, <MealHistoryFood>[]),
      );
      foods.add(
        MealHistoryFood(
          foodSource: FoodSource.values.byName(row.read<String>('food_source')),
          foodId: row.read<String>('food_id'),
          name: row.read<String>('name'),
        ),
      );
    }
    return [
      for (final (row, foods) in byMeal.values)
        MealHistoryRecord(
          foods: foods,
          count: row.read<int>('meal_count'),
          lastMealId: row.read<String>('meal_id'),
          lastStartedAt: row.read<DateTime>('started_at').toUtc(),
        ),
    ];
  }

  /// The Food Entries with [ids], in any order; ids with no row are absent.
  Future<List<FoodEntryRecord>> listFoodEntriesByIds(List<String> ids) async {
    if (ids.isEmpty) {
      return const <FoodEntryRecord>[];
    }
    final rows = await (_database.select(_database.foodEntries)
          ..where((row) => row.id.isIn(ids)))
        .get();
    return rows.map(_foodEntryFromRow).toList(growable: false);
  }

  Future<NutritionDayRecord> nutritionDay(NutritionDayDate localDate) async {
    final mealRows = await _activeMealQuery(localDate: localDate).get();
    final mealIds = mealRows.map((row) => row.id).toSet();
    final entryRows = mealIds.isEmpty
        ? <FoodEntryRow>[]
        : await _activeFoodEntryQuery(mealIds: mealIds).get();
    final mealTypeRows = await _activeMealTypeQuery().get();
    return _nutritionDayFromRows(
      localDate,
      mealRows,
      entryRows,
      mealTypeRows,
    );
  }

  Stream<NutritionDayRecord> watchNutritionDay(
    NutritionDayDate localDate,
  ) {
    return _watchNutritionRows(
      _activeMealQuery(localDate: localDate).watch(),
      (mealRows, entryRows, mealTypeRows) => _nutritionDayFromRows(
        localDate,
        mealRows,
        entryRows,
        mealTypeRows,
      ),
    );
  }

  /// One active Meal with its active Food Entries in position order, re-read
  /// whenever either changes; null while the Meal is missing or archived.
  ///
  /// The Meal screen follows one Meal, not one day
  /// (docs/designs/meal-logging.md §3, §6): a time edit across midnight moves
  /// the Meal to another Nutrition Day (§1), and [watchNutritionDay] would
  /// lose it there. Delete meal archives it, so the screen sees null and
  /// closes.
  Stream<NutritionDayMealRecord?> watchMeal(String mealId) {
    return _watchNutritionRows(
      _activeMealQuery(id: mealId).watch(),
      (mealRows, entryRows, _) => mealRows.isEmpty
          ? null
          : NutritionDayMealRecord(
              meal: _mealFromRow(mealRows.first),
              entries: entryRows.map(_foodEntryFromRow),
            ),
    );
  }

  Stream<T> _watchNutritionRows<T>(
    Stream<List<MealRow>> mealRows,
    T Function(
      List<MealRow> mealRows,
      List<FoodEntryRow> entryRows,
      List<MealTypeRow> mealTypeRows,
    ) build,
  ) {
    late final StreamSubscription<List<MealRow>> mealSubscription;
    StreamSubscription<List<FoodEntryRow>>? entrySubscription;
    late final StreamSubscription<List<MealTypeRow>> mealTypeSubscription;
    final controller = StreamController<T>();
    List<MealRow>? latestMeals;
    List<FoodEntryRow>? latestEntries;
    List<MealTypeRow>? latestMealTypes;
    List<String> watchedMealIds = const <String>[];
    List<MealRow>? emittedMeals;
    List<FoodEntryRow>? emittedEntries;
    List<MealTypeRow>? emittedMealTypes;

    void emitIfReady() {
      final mealRows = latestMeals;
      final entryRows = latestEntries;
      final mealTypeRows = latestMealTypes;
      if (mealRows == null || entryRows == null || mealTypeRows == null) {
        return;
      }

      if (_sameRowList(emittedMeals, mealRows) &&
          _sameRowList(emittedEntries, entryRows) &&
          _sameRowList(emittedMealTypes, mealTypeRows)) {
        return;
      }

      emittedMeals = List<MealRow>.of(mealRows, growable: false);
      emittedEntries = List<FoodEntryRow>.of(entryRows, growable: false);
      emittedMealTypes = List<MealTypeRow>.of(mealTypeRows, growable: false);
      controller.add(
        build(mealRows, entryRows, mealTypeRows),
      );
    }

    void watchEntriesFor(List<MealRow> mealRows) {
      final mealIds = mealRows.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedMealIds, mealIds) && latestEntries != null) {
        emitIfReady();
        return;
      }

      watchedMealIds = mealIds;
      latestEntries = null;
      entrySubscription?.cancel().ignore();
      entrySubscription = null;
      if (mealIds.isEmpty) {
        latestEntries = const <FoodEntryRow>[];
        emitIfReady();
        return;
      }

      entrySubscription =
          _activeFoodEntryQuery(mealIds: mealIds).watch().listen(
        (rows) {
          latestEntries = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    }

    controller.onListen = () {
      mealSubscription = mealRows.listen(
        (rows) {
          latestMeals = rows;
          watchEntriesFor(rows);
        },
        onError: controller.addError,
      );
      mealTypeSubscription = _activeMealTypeQuery().watch().listen(
        (rows) {
          latestMealTypes = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      mealSubscription.cancel().ignore();
      entrySubscription?.cancel().ignore();
      mealTypeSubscription.cancel().ignore();
    };

    return controller.stream;
  }

  SimpleSelectStatement<$MealsTable, MealRow> _activeMealQuery({
    String? id,
    NutritionDayDate? localDate,
    NutritionDayRange? range,
  }) {
    final query = _database.select(_database.meals)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (id != null) {
          predicate = predicate & row.id.equals(id);
        }
        if (localDate != null) {
          predicate = predicate & row.localDate.equals(localDate.storageValue);
        }
        if (range != null) {
          // `local_date` is a YYYY-MM-DD string, so a lexicographic BETWEEN is
          // exactly a calendar-day range filter.
          predicate = predicate &
              row.localDate.isBiggerOrEqualValue(range.start.storageValue) &
              row.localDate.isSmallerOrEqualValue(range.end.storageValue);
        }
        return predicate;
      })
      ..orderBy([
        (row) => OrderingTerm.asc(row.startedAt),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query;
  }

  /// Reads the derived `Nutrition Day` for every calendar day in [range],
  /// inclusive. A day with no logged `Meal`s yields an empty record (a
  /// genuine zero day, never a gap). Totals/trends are derived on read over
  /// `Food Entry` snapshots — this reads nothing new and writes nothing;
  /// there is no recalculate/repair path.
  Future<List<NutritionDayRecord>> nutritionDaysInRange(
    NutritionDayRange range,
  ) async {
    final mealRows = await _activeMealQuery(range: range).get();
    final mealIds = mealRows.map((row) => row.id).toSet();
    final entryRows = mealIds.isEmpty
        ? <FoodEntryRow>[]
        : await _activeFoodEntryQuery(mealIds: mealIds).get();
    final mealTypeRows = await _activeMealTypeQuery().get();

    return _nutritionDaysInRangeFromRows(
      range,
      mealRows,
      entryRows,
      mealTypeRows,
    );
  }

  /// Reactive variant of [nutritionDaysInRange]: re-emits whenever any `Meal`,
  /// `Food Entry`, or `Meal Type` changes, so derived totals/trends invalidate
  /// mechanically on a `Food Entry` change — no manual recalculate path.
  Stream<List<NutritionDayRecord>> watchNutritionDaysInRange(
    NutritionDayRange range,
  ) {
    return _watchNutritionRows(
      _activeMealQuery(range: range).watch(),
      (mealRows, entryRows, mealTypeRows) => _nutritionDaysInRangeFromRows(
        range,
        mealRows,
        entryRows,
        mealTypeRows,
      ),
    );
  }

  SimpleSelectStatement<$MealTypesTable, MealTypeRow> _activeMealTypeQuery() {
    final query = _database.select(_database.mealTypes)
      ..where((row) => row.deletedAt.isNull())
      ..orderBy([
        (row) => OrderingTerm.asc(row.sortOrder),
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query;
  }

  SimpleSelectStatement<$FoodsTable, FoodRow> _activeFoodQuery() {
    final query = _database.select(_database.foods)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.foodSource.equals(FoodSource.user.name),
      )
      ..orderBy([
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query;
  }

  SimpleSelectStatement<$FoodEntriesTable, FoodEntryRow> _activeFoodEntryQuery({
    Iterable<String>? mealIds,
  }) {
    final normalizedMealIds = mealIds?.toSet();
    final query = _database.select(_database.foodEntries)
      ..where((row) => row.deletedAt.isNull());
    if (normalizedMealIds != null && normalizedMealIds.isNotEmpty) {
      query.where((row) => row.mealId.isIn(normalizedMealIds));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.mealId),
      (row) => OrderingTerm.asc(row.position),
      (row) => OrderingTerm.asc(row.id),
    ]);
    return query;
  }

  /// Creates the Meal row for [draft]. [id] is the id a [PendingMeal]
  /// minted (through [_resolveMealTarget]); a new id is minted when null.
  Future<String> _createMeal(
    MealDraft draft,
    WriteContext context, {
    String? id,
  }) async {
    final startedAt = draft.startedAt;
    final endedAt = draft.endedAt;

    // The SHARED two-tier validator (docs/designs/meal-logging.md §8), as the
    // Dose write runs `validateDose`: a hard reject (an end not after the
    // start, an empty Meal Type) throws here so nothing is persisted. The
    // `meal_time_in_future` soft warning never blocks the write: the Meal
    // screen asks the user to confirm a future time before it saves (§6).
    validateMealTime(
      MealTimeInput(
        startedAt: startedAt,
        endedAt: endedAt,
        mealType: draft.mealType,
      ),
      now: context.timestamp,
    ).throwIfRejected();

    final mealId = id ?? _repositories._ids.create(context.timestamp);
    final deviceZone = _deviceZoneAt(startedAt);
    // The offset frozen at the Meal's own instant, not at the moment of
    // logging, so a summer Meal back-filled in winter keeps its own day
    // (docs/designs/meal-logging.md §1).
    final timezoneOffsetMinutes =
        draft.timezoneOffsetMinutes ?? deviceZone.offsetMinutes;
    // The local date is always derived from the instant and the frozen
    // offset; `localDateAtOffset` is the single rule that writes
    // `meals.local_date` (docs/designs/meal-logging.md §1).
    final localDate = _nutritionDayDateAtOffset(
      startedAt,
      timezoneOffsetMinutes,
    );
    final timezone = _normalizeOptionalText(draft.timezone) ?? deviceZone.label;

    await _database.into(_database.meals).insert(
          MealsCompanion.insert(
            id: mealId,
            mealType: _normalizeMealTypeForStorage(draft.mealType),
            startedAt: startedAt.toUtc(),
            timezone: timezone,
            localDate: Value<String>(localDate.storageValue),
            timezoneOffsetMinutes: Value<int?>(timezoneOffsetMinutes),
            timePrecision: Value<String>(draft.timePrecision.name),
            endedAt: Value<DateTime?>(endedAt?.toUtc()),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireMealRow(mealId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.mealsTable,
      entityId: mealId,
      beforeImage: null,
      afterImage: _mealImage(after),
    );

    return mealId;
  }

  Future<String> _createMealType(
    MealTypeDraft draft,
    WriteContext context,
  ) async {
    await _ensureUniqueActiveMealTypeName(draft.name);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.mealTypes).insert(
          _mealTypeCompanionFromDraft(
            draft,
            context.timestamp,
          ).copyWith(id: Value<String>(id)),
        );

    final after = await _requireMealTypeRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.mealTypesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _mealTypeImage(after),
    );

    return id;
  }

  Future<void> _ensureUniqueActiveMealTypeName(
    String name, {
    String? exceptId,
  }) async {
    final normalizedName = _normalizeMealTypeName(name);
    final rows = await _activeMealTypeQuery().get();
    final duplicate = rows.any(
      (row) =>
          row.id != exceptId &&
          _normalizeMealTypeName(row.name) == normalizedName,
    );
    if (duplicate) {
      throw DuplicateMealTypeNameException(name);
    }
  }

  Future<String> _createUserFood(
    UserFoodDraft draft,
    WriteContext context,
  ) async {
    await _ensureUniqueActiveUserFoodName(draft.name);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.foods).insert(
          _userFoodCompanionFromDraft(
            draft,
            context.timestamp,
          ).copyWith(id: Value<String>(id)),
        );

    final after = await _requireFoodRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _foodImage(after),
    );

    return id;
  }

  Future<String> _createRecipe(
    RecipeDraft draft,
    WriteContext context,
  ) async {
    await _ensureUniqueActiveUserFoodName(draft.name);
    final normalized = await _normalizeRecipeDraft(draft);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.foods).insert(
          _recipeFoodCompanionFromDraft(
            name: draft.name,
            normalizedRecipe: normalized,
            timestamp: context.timestamp,
          ).copyWith(id: Value<String>(id)),
        );

    final after = await _requireFoodRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _foodImage(after),
    );

    return id;
  }

  Future<void> _ensureUniqueActiveUserFoodName(
    String name, {
    String? exceptId,
  }) async {
    final normalizedName = _normalizeFoodName(name);
    final rows = await _activeFoodQuery().get();
    final duplicate = rows.any(
      (row) =>
          row.id != exceptId && _normalizeFoodName(row.name) == normalizedName,
    );
    if (duplicate) {
      throw DuplicateUserFoodNameException(name);
    }
  }

  /// Writes a Quick Entry into [mealId] after the shared
  /// [validateFoodEntryNutrition]: a hard reject throws, and the caller's
  /// transaction rolls back anything it wrote first (a Meal a
  /// [NewMealTarget] created). Returns the id and the soft warnings.
  Future<_CreatedFoodEntry> _createQuickEntry({
    required String mealId,
    required QuickFoodEntryDraft draft,
    required WriteContext context,
  }) async {
    final validation = validateFoodEntryNutrition(nutrients: draft.nutrients);
    validation.throwIfRejected();

    final meal = await _requireMealRow(mealId);
    if (meal.deletedAt != null) {
      throw StateError('Cannot add a Food Entry to an archived Meal: $mealId.');
    }

    final id = _repositories._ids.create(context.timestamp);
    final activeEntries = await _activeFoodEntryQuery(
      mealIds: <String>{mealId},
    ).get();

    await _database.into(_database.foodEntries).insert(
          FoodEntriesCompanion.insert(
            id: id,
            mealId: mealId,
            entryKind: Value<String>(FoodEntryKind.quickEntry.name),
            position: activeEntries.length,
            name: _normalizeFoodEntryNameForStorage(draft.name),
            nutrientValuesJson: draft.nutrients.toJsonString(),
            foodId: const Value<String?>(null),
            portionJson: const Value<String?>(null),
            foodSource: const Value<String?>(null),
            isLiquid: const Value<bool?>(null),
            servingLabel: const Value<String?>(null),
            servingSize: const Value<double?>(null),
            packageSize: const Value<double?>(null),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireFoodEntryRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodEntriesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _foodEntryImage(after),
    );

    return _CreatedFoodEntry(
      foodEntryId: id,
      warnings: validation.warnings,
    );
  }

  Future<_CreatedFoodEntry> _createFoodEntry({
    required FoodEntryDraft draft,
    required WriteContext context,
  }) async {
    final food = await _requireFoodRow(draft.foodId);
    if (food.deletedAt != null) {
      throw StateError('Cannot log an archived User Food: ${draft.foodId}.');
    }
    _ensureUserFood(food);

    return _createFoodEntrySnapshot(
      draft: _userFoodEntryDraft(
        _userFoodFromRow(food),
        mealId: draft.mealId,
        portion: draft.portion,
      ),
      context: context,
    );
  }

  /// The snapshot a Food Entry of [food] stores: the User Food as it reads
  /// now, at [portion], in [mealId]. Shared by [logFoodEntry] and Log again's
  /// re-read of a User Food (docs/designs/meal-logging.md §3).
  FoodEntrySnapshotDraft _userFoodEntryDraft(
    UserFoodRecord food, {
    required String mealId,
    required Portion portion,
  }) {
    return FoodEntrySnapshotDraft(
      mealId: mealId,
      foodId: food.id,
      name: food.name,
      foodSource: food.foodSource,
      nutrientsPer100: food.nutrientsPer100,
      isLiquid: food.isLiquid,
      servingLabel: food.servingLabel,
      servingSize: food.servingSize,
      packageSize: food.packageSize,
      portion: portion,
    );
  }

  Future<_CreatedFoodEntry> _createFoodEntrySnapshot({
    required FoodEntrySnapshotDraft draft,
    required WriteContext context,
  }) async {
    final meal = await _requireMealRow(draft.mealId);
    if (meal.deletedAt != null) {
      throw StateError(
        'Cannot add a Food Entry to an archived Meal: ${draft.mealId}.',
      );
    }
    final normalizedServing = _normalizeServing(
      label: draft.servingLabel,
      size: draft.servingSize,
    );
    final normalizedPackageSize = _normalizeOptionalPositive(
      draft.packageSize,
      'packageSize',
    );
    _requireAllowedPortion(
      isLiquid: draft.isLiquid,
      servingLabel: normalizedServing.label,
      servingSize: normalizedServing.size,
      packageSize: normalizedPackageSize,
      portion: draft.portion,
    );
    final resolvedBaseQuantity = resolvePortionBaseQuantity(
      draft.portion,
      servingSize: normalizedServing.size,
      packageSize: normalizedPackageSize,
    );
    final validation = validateFoodEntryNutrition(
      nutrients: draft.nutrientsPer100.scale(resolvedBaseQuantity / 100),
      resolvedBaseQuantity: resolvedBaseQuantity,
    );
    validation.throwIfRejected();

    final id = _repositories._ids.create(context.timestamp);
    final activeEntries = await _activeFoodEntryQuery(
      mealIds: <String>{draft.mealId},
    ).get();

    await _database.into(_database.foodEntries).insert(
          FoodEntriesCompanion.insert(
            id: id,
            mealId: draft.mealId,
            entryKind: Value<String>(FoodEntryKind.food.name),
            position: activeEntries.length,
            name: _normalizeFoodEntryNameForStorage(draft.name),
            nutrientValuesJson: draft.nutrientsPer100.toJsonString(),
            foodId: Value<String?>(draft.foodId),
            portionJson: Value<String?>(draft.portion.toJsonString()),
            foodSource: Value<String?>(draft.foodSource.name),
            isLiquid: Value<bool?>(draft.isLiquid),
            servingLabel: Value<String?>(normalizedServing.label),
            servingSize: Value<double?>(normalizedServing.size),
            packageSize: Value<double?>(normalizedPackageSize),
            importSource: Value<String?>(draft.importSource),
            importExternalId: Value<String?>(draft.importExternalId),
            importProvider: Value<String?>(draft.importProvider),
            reviewFlagsJson: Value<String?>(
              draft.reviewFlags.isEmpty
                  ? null
                  : NutritionReviewFlag.encode(draft.reviewFlags),
            ),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireFoodEntryRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodEntriesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _foodEntryImage(after),
    );

    return _CreatedFoodEntry(
      foodEntryId: id,
      warnings: validation.warnings,
    );
  }

  Future<void> _deleteFoodEntryRow(
    FoodEntryRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.foodEntries)
          ..where((row) => row.id.equals(before.id)))
        .write(
      FoodEntriesCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _requireFoodEntryRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.foodEntriesTable,
      entityId: before.id,
      beforeImage: _foodEntryImage(before),
      afterImage: _foodEntryImage(after),
    );
  }

  Future<MealRow> _requireMealRow(String id) async {
    final row = await (_database.select(_database.meals)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Meal not found: $id.');
    }
    return row;
  }

  Future<MealTypeRow?> _mealTypeRowById(String id) {
    return (_database.select(_database.mealTypes)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
  }

  Future<MealTypeRow> _requireMealTypeRow(String id) async {
    final row = await _mealTypeRowById(id);
    if (row == null) {
      throw StateError('Meal Type not found: $id.');
    }
    return row;
  }

  Future<FoodRow> _requireFoodRow(String id) async {
    final row = await (_database.select(_database.foods)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Food not found: $id.');
    }
    return row;
  }

  Future<FoodEntryRow> _requireFoodEntryRow(String id) async {
    final row = await (_database.select(_database.foodEntries)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Food Entry not found: $id.');
    }
    return row;
  }

  FoodsCompanion _userFoodCompanionFromDraft(
    UserFoodDraft draft,
    DateTime timestamp,
  ) {
    final normalizedServing = _normalizeServing(
      label: draft.servingLabel,
      size: draft.servingSize,
    );
    return FoodsCompanion(
      name: Value<String>(_normalizeFoodNameForStorage(draft.name)),
      foodSource: Value<String>(FoodSource.user.name),
      nutrientValuesJson: Value<String>(draft.nutrientsPer100.toJsonString()),
      isLiquid: Value<bool>(draft.isLiquid),
      servingLabel: Value<String?>(normalizedServing.label),
      servingSize: Value<double?>(normalizedServing.size),
      packageSize: Value<double?>(_normalizeOptionalPositive(
        draft.packageSize,
        'packageSize',
      )),
      updatedAt: Value<DateTime>(timestamp),
    );
  }

  Future<_NormalizedRecipeDraft> _normalizeRecipeDraft(
    RecipeDraft draft,
  ) async {
    final normalizedServingCount = _normalizeOptionalPositive(
      draft.servingCount,
      'servingCount',
    )!;
    if (draft.ingredients.isEmpty) {
      throw ArgumentError.value(
        draft.ingredients,
        'ingredients',
        'Recipe requires at least one ingredient.',
      );
    }

    final normalizedIngredients = <RecipeIngredient>[];
    for (final ingredient in draft.ingredients) {
      final normalizedServing = _normalizeServing(
        label: ingredient.servingLabel,
        size: ingredient.servingSize,
      );
      final normalizedPackageSize = _normalizeOptionalPositive(
        ingredient.packageSize,
        'packageSize',
      );
      final normalized = RecipeIngredient(
        foodId: _normalizeRequiredText(ingredient.foodId, 'foodId'),
        name: _normalizeFoodEntryNameForStorage(ingredient.name),
        foodSource: ingredient.foodSource,
        nutrientsPer100: ingredient.nutrientsPer100,
        isLiquid: ingredient.isLiquid,
        portion: ingredient.portion,
        servingLabel: normalizedServing.label,
        servingSize: normalizedServing.size,
        packageSize: normalizedPackageSize,
      );
      _requireAllowedPortion(
        isLiquid: normalized.isLiquid,
        servingLabel: normalized.servingLabel,
        servingSize: normalized.servingSize,
        packageSize: normalized.packageSize,
        portion: normalized.portion,
      );
      await _validateRecipeIngredientSource(normalized);
      normalized.resolvedBaseQuantity;
      normalizedIngredients.add(normalized);
    }

    return _NormalizedRecipeDraft(
      ingredients: List<RecipeIngredient>.unmodifiable(normalizedIngredients),
      servingCount: normalizedServingCount,
      nutrition: deriveRecipeNutrition(
        ingredients: normalizedIngredients,
        servingCount: normalizedServingCount,
      ),
    );
  }

  Future<void> _validateRecipeIngredientSource(
    RecipeIngredient ingredient,
  ) async {
    switch (ingredient.foodSource) {
      case FoodSource.user:
        final row = await _requireFoodRow(ingredient.foodId);
        _ensureUserFood(row);
        if (row.deletedAt != null) {
          throw StateError(
            'Cannot use an archived User Food as a Recipe ingredient: '
            '${ingredient.foodId}.',
          );
        }
        if (_isRecipeRow(row)) {
          throw UnsupportedError(
            'Recipe nesting is deferred for flat v1 composition.',
          );
        }
      case FoodSource.usda:
        final row = await _repositories.platformFoods.getUsdaFoodById(
          ingredient.foodId,
        );
        if (row == null) {
          throw StateError('USDA Food not found: ${ingredient.foodId}.');
        }
      case FoodSource.openFoodFacts:
        throw UnsupportedError(
          'Open Food Facts Recipe ingredients are not available in this slice.',
        );
      case FoodSource.cronometer:
      case FoodSource.myFitnessPal:
      case FoodSource.yazio:
      case FoodSource.lifesum:
      case FoodSource.imported:
        throw UnsupportedError(
          'Imported Food Entries are read-only observations and cannot be used '
          'as Recipe ingredients.',
        );
    }
  }

  FoodsCompanion _recipeFoodCompanionFromDraft({
    required String name,
    required _NormalizedRecipeDraft normalizedRecipe,
    required DateTime timestamp,
  }) {
    return FoodsCompanion(
      name: Value<String>(_normalizeFoodNameForStorage(name)),
      foodSource: Value<String>(FoodSource.user.name),
      nutrientValuesJson: Value<String>(
        normalizedRecipe.nutrition.nutrientsPer100.toJsonString(),
      ),
      isLiquid: const Value<bool>(false),
      servingLabel: const Value<String?>('serving'),
      servingSize: Value<double?>(normalizedRecipe.nutrition.servingSize),
      packageSize: const Value<double?>(null),
      recipeIngredientsJson: Value<String?>(
        _recipeIngredientsToJsonString(normalizedRecipe.ingredients),
      ),
      recipeServingCount: Value<double?>(normalizedRecipe.servingCount),
      updatedAt: Value<DateTime>(timestamp),
    );
  }

  MealTypesCompanion _mealTypeCompanionFromDraft(
    MealTypeDraft draft,
    DateTime timestamp,
  ) {
    return MealTypesCompanion(
      name: Value<String>(_normalizeMealTypeForStorage(draft.name)),
      sortOrder: Value<int>(_normalizeMealTypeSortOrder(draft.sortOrder)),
      updatedAt: Value<DateTime>(timestamp),
    );
  }

  void _ensureUserFood(FoodRow row) {
    if (row.foodSource != FoodSource.user.name) {
      throw UnsupportedError('Only User Food is editable in this slice.');
    }
  }

  void _ensureNotRecipe(FoodRow row) {
    if (_isRecipeRow(row)) {
      throw UnsupportedError('Use Recipe editing for Recipe foods.');
    }
  }

  void _requireAllowedPortion({
    required bool isLiquid,
    required String? servingLabel,
    required double? servingSize,
    required double? packageSize,
    required Portion portion,
  }) {
    final available = availablePortionUnitsForFood(
      isLiquid: isLiquid,
      servingLabel: servingLabel,
      servingSize: servingSize,
      packageSize: packageSize,
    );
    if (!available.contains(portion.unit)) {
      throw ArgumentError.value(
        portion.unit,
        'portion.unit',
        'Portion unit is not available for this Food.',
      );
    }
  }
}

class _CreatedFoodEntry {
  const _CreatedFoodEntry({
    required this.foodEntryId,
    required this.warnings,
  });

  final String foodEntryId;
  final List<NutrientValidationIssue> warnings;
}

/// The result of creating a `Compound`: the single reversible Activity Log
/// [batchId] for the create and the new [compoundId].
class CreateCompoundResult {
  const CreateCompoundResult({
    required this.batchId,
    required this.compoundId,
  });

  final String batchId;
  final String compoundId;
}

/// The result of logging a `Dose`: the single Activity Log [batchId] for the
/// write, the new [doseId], and any non-blocking [warnings]. The shared two-tier
/// validator guards the logging path: hard-reject rules throw before
/// anything persists, while soft-warn rules surface here as their stable rule
/// ids without blocking the save (PROTOCOLS.md §6).
class LogDoseResult {
  LogDoseResult({
    required this.batchId,
    required this.doseId,
    List<String> warnings = const <String>[],
  }) : warnings = List<String>.unmodifiable(warnings);

  final String batchId;
  final String doseId;
  final List<String> warnings;
}

/// The result of creating a `Protocol`: the single reversible Activity Log
/// [batchId] covering the Protocol row and its member rows, and the new
/// [protocolId].
class CreateProtocolResult {
  const CreateProtocolResult({
    required this.batchId,
    required this.protocolId,
  });

  final String batchId;
  final String protocolId;
}

/// The account-level Settings repository. Owns the synced
/// `user_settings` singleton — the account half of `AppSettings` (theme, unit
/// system, week start, default weight increment, home-screen display, and the
/// logging-workflow toggles). Every write flows through the Activity Log like
/// every other synced domain, local-first with no network. Device-level
/// settings never reach here; they stay in the local `settings.json`.
class AccountSettingsRepository {
  AccountSettingsRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  /// The single (non-tombstoned) account-level Settings row, or null when the
  /// user has never customized any account setting (defaults apply).
  Future<AccountSettings?> load() async {
    final row = await _activeRow();
    return row == null ? null : _accountSettingsFromRow(row);
  }

  Stream<AccountSettings?> watch() {
    return _activeQuery().watch().map(
          (rows) => rows.isEmpty ? null : _accountSettingsFromRow(rows.first),
        );
  }

  /// Upserts the singleton to [settings]. Creates the row (minting a stable
  /// UUIDv7 id) on first write, otherwise LWW-updates the existing row. The
  /// change is recorded as one Activity Log entry so Synced Mode replicates it.
  ///
  /// Throws [SettingsValidationException] for a value the shared validator
  /// hard-rejects, before anything is written.
  Future<void> save(
    AccountSettings settings, {
    String actor = 'app',
    String? batchId,
  }) async {
    validateAccountSettings(settings).throwIfRejected();
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final existing = await _activeRow();
      if (existing == null) {
        final id = _repositories._ids.create(context.timestamp);
        await _database.into(_database.userSettings).insert(
              _companionFromSettings(settings, context.timestamp)
                  .copyWith(id: Value<String>(id)),
            );
        final after = await _requireRow(id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.userSettingsTable,
          entityId: id,
          beforeImage: null,
          afterImage: _userSettingsImage(after),
        );
        return;
      }

      // Compare before writing: the write always stamps `updatedAt`, so an
      // unchanged save would otherwise log (and sync) a spurious change.
      if (_accountSettingsFromRow(existing) == settings) {
        return;
      }

      final before = _userSettingsImage(existing);
      await (_database.update(_database.userSettings)
            ..where((row) => row.id.equals(existing.id)))
          .write(_companionFromSettings(settings, context.timestamp));
      final after = await _requireRow(existing.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.userSettingsTable,
        entityId: existing.id,
        beforeImage: before,
        afterImage: _userSettingsImage(after),
      );
    });
  }

  Future<void> applySyncImage({
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final beforeRow = await (_database.select(_database.userSettings)
            ..where((row) => row.id.equals(id)))
          .getSingleOrNull();
      final localBeforeImage =
          beforeRow == null ? null : _userSettingsImage(beforeRow);

      await _database.into(_database.userSettings).insertOnConflictUpdate(
            _userSettingsSyncCompanionFromImage(image, syncDeviceId: deviceId),
          );

      final afterRow = await _requireRow(id);
      final localAfterImage = _userSettingsImage(afterRow);
      if (localBeforeImage != null &&
          _activityImagesEqual(localBeforeImage, localAfterImage)) {
        return;
      }

      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.userSettingsTable,
        entityId: id,
        beforeImage: activityBeforeImage ?? localBeforeImage,
        afterImage: activityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  Future<UserSettingsRow?> _activeRow() => _activeQuery().getSingleOrNull();

  SimpleSelectStatement<$UserSettingsTable, UserSettingsRow> _activeQuery() {
    return _database.select(_database.userSettings)
      ..where((row) => row.deletedAt.isNull())
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])
      ..limit(1);
  }

  Future<UserSettingsRow> _requireRow(String id) {
    return (_database.select(_database.userSettings)
          ..where((row) => row.id.equals(id)))
        .getSingle();
  }

  UserSettingsCompanion _companionFromSettings(
    AccountSettings settings,
    DateTime timestamp,
  ) {
    return UserSettingsCompanion(
      themePreference: Value<String>(settings.themePreference),
      unitSystem: Value<String>(settings.unitSystem),
      weekStartDay: Value<String>(settings.weekStartDay),
      defaultWeightIncrement: Value<double>(settings.defaultWeightIncrement),
      homeScreenDisplay: Value<String>(settings.homeScreenDisplay),
      prTrackingEnabled: Value<bool>(settings.prTrackingEnabled),
      markSetsCompleteByDefault:
          Value<bool>(settings.markSetsCompleteByDefault),
      autoSelectNextSet: Value<bool>(settings.autoSelectNextSet),
      updatedAt: Value<DateTime>(timestamp),
      deletedAt: const Value<DateTime?>(null),
    );
  }
}

/// The Protocols repository (CONTEXT.md `Compound`/`Dose`/`Protocol Day`). The
/// fourth authored domain, mirroring the training/nutrition write path: every
/// write flows through the Activity Log (PROTOCOLS.md §7; no direct store writes
/// from a controller), local-first with no network (set save confirms without
/// blocking).
///
/// Subtle by construction: the model never classifies a `Compound` by what it
/// is or whether it is legal; only the OTC built-ins come tagged with `Purpose`s
/// (`compound_purposes.dart`). A `Dose` is authored intake, never a `Metric`; the
/// `Protocol Day` is derived on read, nothing stored.
///
class ProtocolsRepository {
  ProtocolsRepository._(this._repositories, this._otcSeedSource);

  final TrainingRepositories _repositories;
  final OtcCompoundSeedSource _otcSeedSource;

  /// Guards against concurrent seed loads (mirrors `CatalogRepository`): the
  /// first caller's future is shared, and cleared on failure so a transient
  /// error can be retried.
  Future<void>? _otcSeedFuture;

  AppDatabase get _database => _repositories.database;

  /// The user's `Purpose` labels for Compounds.
  late final PurposeRepository purposes = PurposeRepository._(_repositories);

  /// Idempotently loads the tiny OTC seed `Compound` library (PROTOCOLS.md §3,
  ///). Mirrors the platform-exercise / usda-food seed precedent: each
  /// seed row carries a STABLE id, so a row already present is skipped — running
  /// the seed twice never duplicates a `Compound`. Each new row is inserted with
  /// its default unit/route (and optional strength) and its Purpose tags, and
  /// recorded in the Activity Log like any other write. The starter Purposes are
  /// seeded the same way, even when the OTC source is empty.
  ///
  /// Every row is stamped with [compoundSeedTimestamp], not the current time, so
  /// a device that seeds before its first pull can't win last-writer-wins over a
  /// rename made on another device (docs/designs/compound-purposes.md, D3).
  ///
  /// Neutral by construction: the seed carries no substance type/legality field.
  /// It is a handful of generic starter rows, not a typed catalogue.
  Future<void> ensureOtcLibrarySeeded({
    String actor = 'otc_seed',
  }) {
    final existingFuture = _otcSeedFuture;
    if (existingFuture != null) {
      return existingFuture;
    }

    late final Future<void> nextFuture;
    nextFuture = _ensureOtcLibrarySeeded(actor: actor).catchError(
      (Object error, StackTrace stackTrace) {
        if (identical(_otcSeedFuture, nextFuture)) {
          _otcSeedFuture = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _otcSeedFuture = nextFuture;
    return nextFuture;
  }

  Future<void> _ensureOtcLibrarySeeded({
    required String actor,
  }) async {
    final context = _repositories._writeContexts.create(actor: actor);

    await _database.transaction(() async {
      await purposes._seedStarterPurposes(context);

      final rows = _otcSeedSource.load();
      if (rows.isEmpty) {
        return;
      }

      // Idempotency is by the seed's STABLE id: a Compound already present
      // (including one the user has since archived) is left untouched. The seed
      // never resurrects an archived row or overwrites user edits.
      final existingIds = (await _database.select(_database.compounds).get())
          .map((row) => row.id)
          .toSet();

      for (final seed in rows) {
        if (existingIds.contains(seed.id)) {
          continue;
        }

        await _database.into(_database.compounds).insert(
              CompoundsCompanion.insert(
                id: seed.id,
                name: seed.name,
                defaultUnit: seed.defaultUnit.name,
                defaultRoute: seed.defaultRoute.name,
                strength: Value<String?>(seed.strength?.storageValue),
                purposeIds: Value<String>(
                  _encodePurposeIds(
                    seedCompoundPurposeIds[seed.id] ?? const <String>[],
                  ),
                ),
                updatedAt: compoundSeedTimestamp,
              ),
            );
        final after = await _requireCompoundRow(seed.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.compoundsTable,
          entityId: seed.id,
          beforeImage: null,
          afterImage: _compoundImage(after),
        );
      }
    });
  }

  /// Tags the seed Compounds an upgrading device already holds untagged
  /// (docs/designs/compound-purposes.md, D3). A row is tagged only while it is
  /// **untouched**: its name equals the seed name, its `purpose_ids` is `[]`, it
  /// has at least one Activity Log entry, and every entry has actor `otc_seed`.
  ///
  /// The Activity Log is the "already ran" record, so no device setting is
  /// needed. The entry this writes makes the row touched, and so does any edit
  /// by the user, an Agent or another device, since a pulled change logs an entry
  /// with its origin actor. An entry pulled with actor `otc_seed` is another
  /// device's seed, which leaves the row untouched. A list the user emptied has
  /// a `manual` entry, so it stays empty, and Erase all data keeps the Activity
  /// Log, so that survives an Erase too.
  ///
  /// Each row gets a new `updatedAt` (the current time, or as [onlyNeverSynced]
  /// says) and an entry with actor `otc_purpose_seed`, so the change syncs and
  /// can be undone. A fresh install inserts the rows tagged and this does
  /// nothing. It is cheap (six rows, one Activity Log query) and does nothing
  /// once every row is touched.
  ///
  /// [onlyNeverSynced] is the signed-out call. A signed-out device can't see
  /// edits made elsewhere, and a Sync Run pushes before it pulls, so a fresh
  /// stamp would beat those edits when it signs in. Two things differ:
  ///
  ///  * A row the server already holds waits for the next signed-in Sync Run,
  ///    which backfills it after its pull.
  ///  * A row that never synced may still have a server copy, because seed ids
  ///    are shared across an account's devices. It is stamped one second past
  ///    its own `updatedAt`, not the current time. That beats only this device's
  ///    pending `otc_seed` entry, which would drop an unchanged stamp as a tie,
  ///    and loses to any edit made since this device seeded. One second, because
  ///    Drift stores a DateTime as whole seconds.
  Future<void> backfillSeedPurposes({bool onlyNeverSynced = false}) {
    final context = _repositories._writeContexts.create(
      actor: 'otc_purpose_seed',
    );
    return _database.transaction(() async {
      final candidateQuery = _database.select(_database.compounds)
        ..where(
          (row) =>
              row.id.isIn(seedCompoundPurposeIds.keys) &
              row.purposeIds.equals('[]'),
        );
      if (onlyNeverSynced) {
        candidateQuery.where((row) => row.syncPreviouslySynced.equals(false));
      }
      final candidates = await candidateQuery.get();
      if (candidates.isEmpty) {
        return;
      }
      final seedNames = <String, String>{
        for (final seed in _otcSeedSource.load()) seed.id: seed.name,
      };
      final entries = await (_database.select(_database.activityLog)
            ..where(
              (row) =>
                  row.entityTable.equals(AppDatabase.compoundsTable) &
                  row.entityId.isIn(candidates.map((row) => row.id)),
            ))
          .get();
      final actorsByCompoundId = <String, Set<String>>{};
      for (final entry in entries) {
        (actorsByCompoundId[entry.entityId] ??= <String>{}).add(entry.actor);
      }
      for (final before in candidates) {
        final actors = actorsByCompoundId[before.id];
        if (before.name != seedNames[before.id] ||
            actors == null ||
            actors.any((actor) => actor != 'otc_seed')) {
          continue;
        }
        await (_database.update(_database.compounds)
              ..where((row) => row.id.equals(before.id)))
            .write(
          CompoundsCompanion(
            purposeIds: Value<String>(
              _encodePurposeIds(seedCompoundPurposeIds[before.id]!),
            ),
            updatedAt: Value<DateTime>(
              onlyNeverSynced
                  ? before.updatedAt.add(const Duration(seconds: 1))
                  : context.timestamp,
            ),
          ),
        );
        final after = await _requireCompoundRow(before.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.compoundsTable,
          entityId: before.id,
          beforeImage: _compoundImage(before),
          afterImage: _compoundImage(after),
        );
      }
    });
  }

  /// Creates a `Compound` (catalogue/template). One reversible Activity Log
  /// batch; local-first, no network.
  Future<CreateCompoundResult> createCompound(
    CompoundDraft draft, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = await _createCompound(draft, context);
      return CreateCompoundResult(
        batchId: context.batchId,
        compoundId: id,
      );
    });
  }

  /// Logs a self-describing `Dose` (PROTOCOLS.md §1.1/§1.2). Snapshots the
  /// Compound's name now; captures the timezone and freezes the local date at
  /// log time. One reversible Activity Log batch; local-first.
  ///
  /// With [unskipId] (Save from a "Skipped" row, D8 and CUJ 16), the same
  /// transaction and batch also does [unskipPlannedDose]'s writes for that
  /// Skip, so the row reads "Logged" with no stray Skip behind it.
  Future<LogDoseResult> logDose(
    DoseSnapshotDraft draft, {
    String actor = 'manual',
    String? batchId,
    String? unskipId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final outcome = await _logDose(draft, context);
      if (unskipId != null) {
        await _unskipPlannedDose(unskipId, context);
      }
      return LogDoseResult(
        batchId: context.batchId,
        doseId: outcome.doseId,
        warnings: outcome.warnings,
      );
    });
  }

  /// Logs several self-describing `Dose`s at once ("Log all planned"): one
  /// transaction and one reversible Activity Log batch, so either every Dose
  /// is written or none is. Each runs the same shared two-tier validator as
  /// [logDose]; a hard-reject on any one throws and rolls the whole write
  /// back. The results share [LogDoseResult.batchId], in [drafts] order.
  Future<List<LogDoseResult>> logDoses(
    List<DoseSnapshotDraft> drafts, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final results = <LogDoseResult>[];
      for (final draft in drafts) {
        final outcome = await _logDose(draft, context);
        results.add(
          LogDoseResult(
            batchId: context.batchId,
            doseId: outcome.doseId,
            warnings: outcome.warnings,
          ),
        );
      }
      return List<LogDoseResult>.unmodifiable(results);
    });
  }

  /// Writes a Skip (D8): "not taken, on purpose" for the planned dose
  /// [draft] names. Runs the shared `validateProtocolSkip` first, so a
  /// malformed planned time or a date after [today] throws before anything
  /// is written. Throws a [StateError] when the Protocol row is missing or
  /// tombstoned by undo or delete (`deleted_at` without `archived_on`); an
  /// archived Protocol is accepted, because a Skip records without editing
  /// the Protocol. It doesn't check that the Skip names a planned dose: the
  /// plan can change after a Skip is written, and a Skip that marks nothing
  /// is valid. One row and one Activity Log entry in one transaction and
  /// batch; returns the batch id.
  Future<String> skipPlannedDose(
    ProtocolSkipDraft draft, {
    required ProtocolDayDate today,
    String actor = 'manual',
    String? batchId,
  }) async {
    validateProtocolSkip(
      localDate: draft.localDate,
      plannedLocalTime: draft.plannedLocalTime,
      today: today,
    ).throwIfRejected();
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final protocol = await _requireProtocolRow(draft.protocolId);
      if (protocol.deletedAt != null && protocol.archivedOn == null) {
        throw StateError('Protocol is deleted: ${draft.protocolId}.');
      }
      final id = _repositories._ids.create(context.timestamp);
      await _database.into(_database.protocolSkips).insert(
            ProtocolSkipsCompanion.insert(
              id: id,
              protocolId: draft.protocolId,
              compoundId: draft.compoundId,
              localDate: draft.localDate.storageValue,
              plannedLocalTime: Value<String?>(draft.plannedLocalTime),
              updatedAt: context.timestamp,
            ),
          );
      final after = await _requireProtocolSkipRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.protocolSkipsTable,
        entityId: id,
        beforeImage: null,
        afterImage: _protocolSkipImage(after),
      );
      return context.batchId;
    });
  }

  /// Removes a Skip (D8's Undo skip): tombstones [skipId]. When it is timed,
  /// the same write also tombstones every other non-tombstoned Skip with
  /// the same Protocol, Compound, date and time: two devices can each write
  /// one, only one marks the planned dose, and removing just that one would
  /// leave the row "Skipped". An untimed Skip is removed alone, because each
  /// one answers a different planned dose. Each row gets its own Activity
  /// Log entry, all in one transaction and batch; returns the batch id.
  /// Throws a [StateError] for an unknown id.
  Future<String> unskipPlannedDose(
    String skipId, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _unskipPlannedDose(skipId, context);
      return context.batchId;
    });
  }

  /// [unskipPlannedDose]'s writes, inside the caller's transaction. A Skip
  /// already tombstoned (another device removed it first) is not written
  /// again, but a timed one still sweeps its siblings: the row the caller
  /// read as "Skipped" may be marked by one of them, and removing the Skip
  /// the user tapped must leave it unmarked. Never brings a tombstoned Skip
  /// back.
  Future<void> _unskipPlannedDose(String skipId, WriteContext context) async {
    final target = await _requireProtocolSkipRow(skipId);
    final plannedLocalTime = target.plannedLocalTime;
    final rows = <ProtocolSkipRow>[
      if (target.deletedAt == null) target,
      if (plannedLocalTime != null)
        ...await (_database.select(_database.protocolSkips)
              ..where(
                (row) =>
                    row.deletedAt.isNull() &
                    row.id.equals(skipId).not() &
                    row.protocolId.equals(target.protocolId) &
                    row.compoundId.equals(target.compoundId) &
                    row.localDate.equals(target.localDate) &
                    row.plannedLocalTime.equals(plannedLocalTime),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.id)]))
            .get(),
    ];
    for (final before in rows) {
      await (_database.update(_database.protocolSkips)
            ..where((row) => row.id.equals(before.id)))
          .write(
        ProtocolSkipsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireProtocolSkipRow(before.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.protocolSkipsTable,
        entityId: before.id,
        beforeImage: _protocolSkipImage(before),
        afterImage: _protocolSkipImage(after),
      );
    }
  }

  Future<ProtocolSkipRow> _requireProtocolSkipRow(String id) async {
    final row = await (_database.select(_database.protocolSkips)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Skip not found: $id.');
    }
    return row;
  }

  /// Edits a logged `Dose` in place (amount/unit/route/time), keeping its
  /// identity ('s review surface: tap a Dose to open it for edit).
  /// Runs the SAME shared two-tier validator as [logDose] (PROTOCOLS.md §6) —
  /// a hard-reject throws before anything is written. While the Dose's time
  /// is unchanged, its local date, timezone label and UTC offset are NEVER
  /// re-derived from the device's CURRENT timezone: when
  /// [draft.localDate]/[draft.timezone] are omitted, the ALREADY-FROZEN values
  /// on the existing row carry over untouched (a null offset stays null), so
  /// editing a Dose can never silently move it to a different `Protocol Day`
  /// after the device travels. When the time changes on a Dose with a frozen
  /// UTC offset, the new time is read at that offset, which is kept with the
  /// timezone label, and only the local date is frozen again from it (D6):
  /// an edit corrects when the Dose was taken where it was taken. A Dose
  /// with a null offset has all three frozen again from the device's zone,
  /// as a new log would freeze them. One reversible Activity Log batch;
  /// never bypasses it.
  Future<String> editDose(
    String doseId,
    DoseSnapshotDraft draft, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _editDose(doseId, draft, context);
      return context.batchId;
    });
  }

  /// Tags (or untags) a logged `Dose` to a `Protocol` AFTER the fact
  /// (PROTOCOLS.md §1.4, §1.2) — a lighter path than a full
  /// [editDose] that touches ONLY the tag. Pass a [protocolId] to tag the
  /// Dose to that Protocol (its current name is resolved and snapshotted
  /// alongside the id, mirroring the Compound snapshot, §1.1); pass null to
  /// untag it back to a fully first-class ad-hoc Dose. Never validates the
  /// Protocol as active — an already-archived Protocol can still be tagged/
  /// referenced historically, since tagging never cascades either way. One
  /// reversible Activity Log batch; touches no other Dose field.
  Future<String> tagDoseToProtocol(
    String doseId, {
    required String? protocolId,
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _tagDoseToProtocol(doseId, protocolId, context);
      return context.batchId;
    });
  }

  /// Edits a `Compound`'s catalogue fields (name, default unit/route, strength)
  /// in place. This mutates the live `Compound` row ONLY — by design it never
  /// touches any previously logged `Dose`, whose snapshot is frozen (§1.1).
  /// One reversible Activity Log batch, whose id is returned.
  ///
  /// A save that changes nothing writes no row and no Activity Log entry, and
  /// returns null: the editor sheet saves whatever its fields hold, so an
  /// unchanged Save must not leave an entry for the user to undo.
  Future<String?> editCompound(
    String compoundId,
    CompoundDraft draft, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final changed = await _editCompound(compoundId, draft, context);
      return changed ? context.batchId : null;
    });
  }

  /// Archives a `Compound` (soft-delete via `deletedAt`): it drops from pickers
  /// but its history — and every `Dose` snapshot — survives. No cascade
  /// (PROTOCOLS.md §7). One reversible Activity Log batch.
  Future<String> archiveCompound(
    String compoundId, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _setCompoundDeletedAt(compoundId, context.timestamp, context);
      return context.batchId;
    });
  }

  /// Hard-deletes a `Compound` row from the catalogue. Logged `Dose`s are
  /// untouched and still render from their own snapshot — proof that a `Dose`
  /// has no live dependency on its `Compound` (§1.1). No cascade, ever.
  Future<String> deleteCompound(
    String compoundId, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _deleteCompound(compoundId, context);
      return context.batchId;
    });
  }

  /// Deletes a logged `Dose`. A Dose is user log, so this hard-deletes it to a
  /// tombstone (`deletedAt`), recoverable through the Activity Log (undo
  /// restores the before-image) — and NEVER cascades to its Compound or any
  /// other row (PROTOCOLS.md §7). On the sync rails the tombstone is an ordinary
  /// LWW update that other devices converge to. One reversible Activity Log
  /// batch.
  Future<String> deleteDose(
    String doseId, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _setDoseDeletedAt(doseId, context.timestamp, context);
      return context.batchId;
    });
  }

  Future<void> _setDoseDeletedAt(
    String doseId,
    DateTime deletedAt,
    WriteContext context,
  ) async {
    final before = await _requireDoseRow(doseId);
    await (_database.update(_database.doses)
          ..where((row) => row.id.equals(doseId)))
        .write(
      DosesCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(deletedAt),
      ),
    );

    final after = await _requireDoseRow(doseId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.dosesTable,
      entityId: doseId,
      beforeImage: _doseImage(before),
      afterImage: _doseImage(after),
    );
  }

  /// Applies a pulled `Compound`/`Dose` sync image: upserts the opaque row via
  /// `insertOnConflictUpdate` (stamping the source device + previously-synced)
  /// and appends a sync-acknowledged Activity Log entry so the overwritten value
  /// is recoverable (undo/recovery). Self-describing — a Dose never
  /// requires its `Compound` to be present on this device.
  static const _syncEntityTables = <String>{
    AppDatabase.compoundsTable,
    AppDatabase.dosesTable,
    AppDatabase.protocolSkipsTable,
    AppDatabase.protocolsTable,
    AppDatabase.protocolCompoundsTable,
    AppDatabase.schedulesTable,
    AppDatabase.protocolTargetOutcomesTable,
  };

  Future<void> applySyncImage({
    required String entityTable,
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    if (!_syncEntityTables.contains(entityTable)) {
      throw ArgumentError.value(
        entityTable,
        'entityTable',
        'Unsupported protocols sync entity.',
      );
    }
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final localBeforeImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );

      switch (entityTable) {
        case AppDatabase.compoundsTable:
          await _database.into(_database.compounds).insertOnConflictUpdate(
                _compoundSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.dosesTable:
          await _database.into(_database.doses).insertOnConflictUpdate(
                _doseSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.protocolSkipsTable:
          await _database.into(_database.protocolSkips).insertOnConflictUpdate(
                _protocolSkipSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.protocolsTable:
          await _database.into(_database.protocols).insertOnConflictUpdate(
                _protocolSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.protocolCompoundsTable:
          await _database
              .into(_database.protocolCompounds)
              .insertOnConflictUpdate(
                _protocolCompoundSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.schedulesTable:
          await _database.into(_database.schedules).insertOnConflictUpdate(
                _scheduleSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
        case AppDatabase.protocolTargetOutcomesTable:
          await _database
              .into(_database.protocolTargetOutcomes)
              .insertOnConflictUpdate(
                _protocolTargetOutcomeSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
      }

      final localAfterImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );
      if (localAfterImage == null ||
          (localBeforeImage != null &&
              _activityImagesEqual(localBeforeImage, localAfterImage))) {
        return;
      }

      await _repositories._activityLogWriter.append(
        context,
        entityTable: entityTable,
        entityId: id,
        beforeImage: activityBeforeImage ?? localBeforeImage,
        afterImage: activityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  Future<String> _createCompound(
    CompoundDraft draft,
    WriteContext context,
  ) async {
    final name = draft.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(draft.name, 'name', 'Compound name is empty.');
    }
    // The structured strength serializes to its canonical curated label; storage
    // never carries a free-text strength.
    final strength = draft.strength?.storageValue;
    final id = _repositories._ids.create(context.timestamp);

    await _database.into(_database.compounds).insert(
          CompoundsCompanion.insert(
            id: id,
            name: name,
            defaultUnit: draft.defaultUnit.name,
            defaultRoute: draft.defaultRoute.name,
            strength: Value<String?>(strength),
            purposeIds: Value<String>(
              _encodePurposeIds(draft.purposeIds ?? const <String>[]),
            ),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireCompoundRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.compoundsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _compoundImage(after),
    );

    return id;
  }

  /// Returns whether anything was written.
  Future<bool> _editCompound(
    String compoundId,
    CompoundDraft draft,
    WriteContext context,
  ) async {
    final before = await _requireCompoundRow(compoundId);
    final name = draft.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(draft.name, 'name', 'Compound name is empty.');
    }
    final strength = draft.strength?.storageValue;
    // Null leaves the stored list alone: an editor that doesn't show Purposes
    // must not clear them.
    final draftPurposeIds = draft.purposeIds;
    final purposeIds =
        draftPurposeIds == null ? null : _encodePurposeIds(draftPurposeIds);
    if (before.name == name &&
        before.defaultUnit == draft.defaultUnit.name &&
        before.defaultRoute == draft.defaultRoute.name &&
        before.strength == strength &&
        (purposeIds == null || before.purposeIds == purposeIds)) {
      return false;
    }

    await (_database.update(_database.compounds)
          ..where((row) => row.id.equals(compoundId)))
        .write(
      CompoundsCompanion(
        name: Value<String>(name),
        defaultUnit: Value<String>(draft.defaultUnit.name),
        defaultRoute: Value<String>(draft.defaultRoute.name),
        strength: Value<String?>(strength),
        purposeIds: purposeIds == null
            ? const Value<String>.absent()
            : Value<String>(purposeIds),
        updatedAt: Value<DateTime>(context.timestamp),
      ),
    );

    final after = await _requireCompoundRow(compoundId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.compoundsTable,
      entityId: compoundId,
      beforeImage: _compoundImage(before),
      afterImage: _compoundImage(after),
    );
    return true;
  }

  Future<void> _setCompoundDeletedAt(
    String compoundId,
    DateTime deletedAt,
    WriteContext context,
  ) async {
    final before = await _requireCompoundRow(compoundId);
    await (_database.update(_database.compounds)
          ..where((row) => row.id.equals(compoundId)))
        .write(
      CompoundsCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(deletedAt),
      ),
    );

    final after = await _requireCompoundRow(compoundId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.compoundsTable,
      entityId: compoundId,
      beforeImage: _compoundImage(before),
      afterImage: _compoundImage(after),
    );
  }

  Future<void> _deleteCompound(
    String compoundId,
    WriteContext context,
  ) async {
    final before = await _requireCompoundRow(compoundId);
    await (_database.delete(_database.compounds)
          ..where((row) => row.id.equals(compoundId)))
        .go();

    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.compoundsTable,
      entityId: compoundId,
      beforeImage: _compoundImage(before),
      afterImage: null,
    );
  }

  Future<({String doseId, List<String> warnings})> _logDose(
    DoseSnapshotDraft draft,
    WriteContext context,
  ) async {
    final compoundName = draft.compoundName.trim();
    if (compoundName.isEmpty) {
      throw ArgumentError.value(
        draft.compoundName,
        'compoundName',
        'Dose compound name snapshot is empty.',
      );
    }
    final amountEntered = draft.amountEntered.trim();
    if (amountEntered.isEmpty) {
      throw ArgumentError.value(
        draft.amountEntered,
        'amountEntered',
        'Entered Dose amount must not be empty.',
      );
    }

    // The SHARED two-tier validator guards the logging path (PROTOCOLS.md §6,
    //) — not a Protocols-specific fork. A hard-reject (negative amount,
    // absurd per-dose cap, malformed unit/route) throws here so nothing is
    // persisted; soft warnings (out-of-range-for-unit) are non-blocking and
    // surfaced on the result. The entered amount is the source of truth.
    final validation = validateDose(
      amount: amountEntered,
      unit: draft.unit.name,
      route: draft.route.name,
    );
    validation.throwIfRejected();
    final warnings = validation.warnings
        .map((warning) => warning.rule)
        .toList(growable: false);

    // store the UTC instant, capture the timezone, and freeze the
    // local date from the dose instant when not supplied.
    final tookAtUtc = draft.tookAt.toUtc();
    final timezone = _normalizeOptionalText(draft.timezone) ??
        draft.tookAt.toLocal().timeZoneName;
    final localDate =
        draft.localDate ?? ProtocolDayDate.fromDateTime(draft.tookAt);
    // The UTC offset at the dose instant, frozen beside the local date: with
    // `took_at` it gives the Dose's local clock time for good, which the
    // `timezone` abbreviation cannot. Read from the original value, since
    // `tookAtUtc` carries no zone.
    final timezoneOffsetMinutes =
        draft.tookAt.toLocal().timeZoneOffset.inMinutes;
    final protocolTag = _validateDoseProtocolTag(draft);

    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.doses).insert(
          DosesCompanion.insert(
            id: id,
            compoundId: Value<String?>(draft.compoundId),
            compoundName: compoundName,
            compoundStrength:
                Value<String?>(draft.compoundStrength?.storageValue),
            amountValue: draft.amountValue,
            amountEntered: amountEntered,
            unit: draft.unit.name,
            route: draft.route.name,
            tookAt: tookAtUtc,
            timezone: timezone,
            localDate: Value<String>(localDate.storageValue),
            timezoneOffsetMinutes: Value<int?>(timezoneOffsetMinutes),
            provenance: Value<String>(draft.provenance.name),
            protocolId: Value<String?>(protocolTag.protocolId),
            protocolName: Value<String?>(protocolTag.protocolName),
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireDoseRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.dosesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _doseImage(after),
    );

    return (doseId: id, warnings: warnings);
  }

  Future<void> _editDose(
    String doseId,
    DoseSnapshotDraft draft,
    WriteContext context,
  ) async {
    final before = await _requireDoseRow(doseId);
    final compoundName = draft.compoundName.trim();
    if (compoundName.isEmpty) {
      throw ArgumentError.value(
        draft.compoundName,
        'compoundName',
        'Dose compound name snapshot is empty.',
      );
    }
    final amountEntered = draft.amountEntered.trim();
    if (amountEntered.isEmpty) {
      throw ArgumentError.value(
        draft.amountEntered,
        'amountEntered',
        'Entered Dose amount must not be empty.',
      );
    }

    // The SAME shared two-tier validator guards edits as logging (§6).
    final validation = validateDose(
      amount: amountEntered,
      unit: draft.unit.name,
      route: draft.route.name,
    );
    validation.throwIfRejected();

    final tookAtUtc = draft.tookAt.toUtc();
    final String timezone;
    final ProtocolDayDate localDate;
    final int? timezoneOffsetMinutes;
    if (tookAtUtc == before.tookAt.toUtc()) {
      // Never re-derive the local date/timezone/offset from the
      // (possibly-changed) device timezone while the time stands — an
      // omitted value stays pinned to whatever was ALREADY FROZEN on the
      // row, so an edit can never silently move a Dose to a different
      // Protocol Day after the device travels.
      timezone = _normalizeOptionalText(draft.timezone) ?? before.timezone;
      localDate = draft.localDate ?? ProtocolDayDate.parse(before.localDate);
      timezoneOffsetMinutes = before.timezoneOffsetMinutes;
    } else if (before.timezoneOffsetMinutes case final offset?) {
      // A new time on a Dose with a frozen offset corrects when it was taken
      // WHERE it was taken (D6): the time is read at that offset, which the
      // Dose keeps, as it keeps its timezone label, and only the local date
      // is frozen again, from the new time at that offset. Reading it in
      // the device's current zone would move a Dose logged abroad by the
      // difference between the two zones.
      timezone = _normalizeOptionalText(draft.timezone) ?? before.timezone;
      final local = clockAtOffset(tookAtUtc, offset);
      localDate = draft.localDate ??
          ProtocolDayDate(year: local.year, month: local.month, day: local.day);
      timezoneOffsetMinutes = offset;
    } else {
      // A new time on a Dose with no frozen offset (logged before offsets
      // were recorded): freeze all three again from the device's zone,
      // exactly as logging it would.
      timezone = _normalizeOptionalText(draft.timezone) ??
          draft.tookAt.toLocal().timeZoneName;
      localDate = draft.localDate ?? ProtocolDayDate.fromDateTime(draft.tookAt);
      timezoneOffsetMinutes = draft.tookAt.toLocal().timeZoneOffset.inMinutes;
    }
    final protocolTag = _validateDoseProtocolTag(draft);

    await (_database.update(_database.doses)
          ..where((row) => row.id.equals(doseId)))
        .write(
      DosesCompanion(
        compoundId: Value<String?>(draft.compoundId),
        compoundName: Value<String>(compoundName),
        compoundStrength: Value<String?>(draft.compoundStrength?.storageValue),
        amountValue: Value<double>(draft.amountValue),
        amountEntered: Value<String>(amountEntered),
        unit: Value<String>(draft.unit.name),
        route: Value<String>(draft.route.name),
        tookAt: Value<DateTime>(tookAtUtc),
        timezone: Value<String>(timezone),
        localDate: Value<String>(localDate.storageValue),
        timezoneOffsetMinutes: Value<int?>(timezoneOffsetMinutes),
        provenance: Value<String>(draft.provenance.name),
        protocolId: Value<String?>(protocolTag.protocolId),
        protocolName: Value<String?>(protocolTag.protocolName),
        updatedAt: Value<DateTime>(context.timestamp),
      ),
    );

    final after = await _requireDoseRow(doseId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.dosesTable,
      entityId: doseId,
      beforeImage: _doseImage(before),
      afterImage: _doseImage(after),
    );
  }

  /// Resolves + hard-rejects a [DoseSnapshotDraft]'s Protocol tag pairing:
  /// a non-null [DoseSnapshotDraft.protocolId] requires a non-blank
  /// [DoseSnapshotDraft.protocolName] snapshot (the caller — via
  /// `DoseSnapshotDraft.fromCompound`'s `protocol` param, or built directly —
  /// is responsible for supplying it, mirroring the Compound name/strength
  /// snapshot); a null [DoseSnapshotDraft.protocolId] always normalizes to a
  /// fully untagged Dose, discarding any stray name. This is a soft
  /// reference — it never queries the `protocols` table, so a Dose never
  /// depends on a live Protocol row (self-description holds, PROTOCOLS.md
  /// §1.1).
  ({String? protocolId, String? protocolName}) _validateDoseProtocolTag(
    DoseSnapshotDraft draft,
  ) {
    final protocolId = draft.protocolId;
    if (protocolId == null) {
      return (protocolId: null, protocolName: null);
    }
    final protocolName = draft.protocolName?.trim() ?? '';
    if (protocolName.isEmpty) {
      throw ArgumentError.value(
        draft.protocolName,
        'protocolName',
        'A Dose tagged to a Protocol requires its name snapshot.',
      );
    }
    return (protocolId: protocolId, protocolName: protocolName);
  }

  Future<void> _tagDoseToProtocol(
    String doseId,
    String? protocolId,
    WriteContext context,
  ) async {
    final before = await _requireDoseRow(doseId);

    // Resolving the CURRENT Protocol name only happens at the moment of
    // tagging — once written, the Dose reads its own frozen snapshot, never
    // a live Protocol row (§1.1). Any Protocol (including an archived one)
    // may be tagged; tagging never cascades either way (PROTOCOLS.md §7).
    String? protocolName;
    if (protocolId != null) {
      final protocolRow = await _requireProtocolRow(protocolId);
      protocolName = protocolRow.name;
    }

    if (before.protocolId == protocolId &&
        before.protocolName == protocolName) {
      return;
    }

    await (_database.update(_database.doses)
          ..where((row) => row.id.equals(doseId)))
        .write(
      DosesCompanion(
        protocolId: Value<String?>(protocolId),
        protocolName: Value<String?>(protocolName),
        updatedAt: Value<DateTime>(context.timestamp),
      ),
    );

    final after = await _requireDoseRow(doseId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.dosesTable,
      entityId: doseId,
      beforeImage: _doseImage(before),
      afterImage: _doseImage(after),
    );
  }

  /// Lists active (non-archived) `Compound`s, newest name order. Archived
  /// Compounds drop from pickers but their history survives (PROTOCOLS.md §7).
  Future<List<CompoundRecord>> listCompounds() async {
    final rows = await _activeCompoundQuery().get();
    return rows.map(_compoundFromRow).toList(growable: false);
  }

  /// Lists active `Compound` source options for read paths that only need a
  /// label. Full `CompoundRecord`s remain available to Dose logging, where
  /// default unit/route and strength are part of the self-describing snapshot.
  Future<List<CompoundOptionRecord>> listCompoundOptions() async {
    final rows = await _activeCompoundQuery().get();
    return _compoundOptionsFromRows(rows);
  }

  /// Lists active `Compound` schedule options for Protocol plan editors. This
  /// carries the default unit/route needed to seed a `Schedule`, without
  /// subscribing those editors to strength/favorite/detail-only changes.
  Future<List<CompoundScheduleOptionRecord>>
      listCompoundScheduleOptions() async {
    final rows = await _activeCompoundQuery().get();
    return _compoundScheduleOptionsFromRows(rows);
  }

  Stream<List<CompoundRecord>> watchCompounds() {
    return _activeCompoundQuery().watch().map(
          (rows) => rows.map(_compoundFromRow).toList(growable: false),
        );
  }

  /// Reactive variant of [listCompoundOptions]. It emits only when the visible
  /// option set changes, so strength/default/favorite edits do not rebuild
  /// source pickers that only render `Compound` identity.
  Stream<List<CompoundOptionRecord>> watchCompoundOptions() {
    return _activeCompoundQuery()
        .watch()
        .map(_compoundOptionsFromRows)
        .distinct(_sameCompoundOptionRecords);
  }

  /// The Compounds named by [ids], archived ones included with `isArchived`
  /// set, for a Protocol editor naming its members: a Protocol keeps a member
  /// whose Compound was archived. Re-emits when an archive changes, unlike
  /// [watchCompoundNamesByIds], which reads active Compounds only.
  Stream<List<CompoundScheduleOptionRecord>> watchCompoundsByIds(
    Set<String> ids,
  ) {
    if (ids.isEmpty) {
      return Stream<List<CompoundScheduleOptionRecord>>.value(
        const <CompoundScheduleOptionRecord>[],
      );
    }

    final query = _database.select(_database.compounds)
      ..where((row) => row.id.isIn(ids))
      ..orderBy([
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
    return query
        .watch()
        .map(_compoundScheduleOptionsFromRows)
        .distinct(_sameCompoundScheduleOptionRecords);
  }

  Stream<Map<String, String>> watchCompoundNamesByIds(Set<String> ids) {
    if (ids.isEmpty) {
      return Stream<Map<String, String>>.value(const <String, String>{});
    }

    return _activeCompoundQuery(ids: ids).watch().map((rows) {
      return Map<String, String>.unmodifiable(
        <String, String>{for (final row in rows) row.id: row.name},
      );
    }).distinct(_stringMapEquals);
  }

  /// Sets a Compound's [isFavorite] UI-affordance flag, mirroring
  /// `ExerciseRepository.setFavorite`. A no-op transaction (no Activity Log
  /// entry) when the flag is already at the requested value. One reversible
  /// Activity Log batch otherwise.
  Future<void> setFavorite(
    String compoundId, {
    required bool isFavorite,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireCompoundRow(compoundId);
      if (before.isFavorite == isFavorite) {
        return;
      }
      await (_database.update(_database.compounds)
            ..where((row) => row.id.equals(compoundId)))
          .write(
        CompoundsCompanion(
          isFavorite: Value<bool>(isFavorite),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireCompoundRow(compoundId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.compoundsTable,
        entityId: compoundId,
        beforeImage: _compoundImage(before),
        afterImage: _compoundImage(after),
      );
    });
  }

  /// The most recently logged distinct Compounds, DERIVED on read from each
  /// Compound's most recent (non-deleted) `Dose.tookAt` — nothing stored.
  /// Small N (default 5): a "recently logged" shortlist, not a
  /// history view. A Compound with no Doses never appears; an archived
  /// Compound is excluded (mirrors [watchCompounds]).
  Future<List<CompoundRecord>> recentCompounds({int limit = 5}) async {
    final rows = await _recentCompoundQuery(limit: limit).get();
    return rows.map(_compoundFromRow).toList(growable: false);
  }

  /// Lightweight id-only variant for the Compound list's Recent section. The
  /// list screen already watches the full active library for Dose logging
  /// defaults, so recency only needs ordered ids from Dose history.
  Future<List<String>> recentCompoundIds({int limit = 5}) {
    return _recentCompoundIdQuery(limit: limit).get();
  }

  /// Reactive variant of [recentCompounds]: a `readsFrom` on both
  /// `compounds`/`doses` re-emits whenever EITHER table changes, so the
  /// derived recency ordering invalidates mechanically (no stored cache).
  Stream<List<CompoundRecord>> watchRecentCompounds({int limit = 5}) {
    return _recentCompoundQuery(limit: limit).watch().map(
          (rows) => rows.map(_compoundFromRow).toList(growable: false),
        );
  }

  /// Reactive id-only variant of [recentCompoundIds]. Table invalidations still
  /// come from both `doses` and `compounds` so archives are reflected, but
  /// unrelated Compound detail edits are filtered out by id-list equality.
  Stream<List<String>> watchRecentCompoundIds({int limit = 5}) {
    return _recentCompoundIdQuery(limit: limit).watch().distinct(_sameRowList);
  }

  Selectable<String> _recentCompoundIdQuery({required int limit}) {
    return _database.customSelect(
      '''
      SELECT recent.compound_id AS compound_id FROM compounds c
      INNER JOIN (
        SELECT compound_id, MAX(took_at) AS last_took_at
        FROM doses
        WHERE deleted_at IS NULL AND compound_id IS NOT NULL
        GROUP BY compound_id
      ) recent ON recent.compound_id = c.id
      WHERE c.deleted_at IS NULL
      ORDER BY recent.last_took_at DESC
      LIMIT ?1
      ''',
      variables: [Variable<int>(limit)],
      readsFrom: {_database.compounds, _database.doses},
    ).map((row) => row.data['compound_id']! as String);
  }

  /// Distinct compoundId ordered by the most recent Dose.tookAt: a raw SQL
  /// aggregate is simplest here (Drift's query builder has no clean
  /// group-by-max-then-join shorthand), scoped to non-deleted Doses with a
  /// soft `compoundId` reference, joined back to the ACTIVE Compound.
  Selectable<CompoundRow> _recentCompoundQuery({required int limit}) {
    return _database.customSelect(
      '''
      SELECT c.* FROM compounds c
      INNER JOIN (
        SELECT compound_id, MAX(took_at) AS last_took_at
        FROM doses
        WHERE deleted_at IS NULL AND compound_id IS NOT NULL
        GROUP BY compound_id
      ) recent ON recent.compound_id = c.id
      WHERE c.deleted_at IS NULL
      ORDER BY recent.last_took_at DESC
      LIMIT ?1
      ''',
      variables: [Variable<int>(limit)],
      readsFrom: {_database.compounds, _database.doses},
    ).map((row) => _database.compounds.map(row.data));
  }

  /// The Compound's most recently logged (non-deleted) `Dose`, DERIVED on read
  /// — nothing stored. Seeds the ≤2-tap "prefill-from-last" Dose
  /// entry sheet (PROTOCOLS.md §5): null when the Compound has never
  /// been logged, so the caller falls back to its default unit/route.
  Future<DoseRecord?> lastDoseFor(String compoundId) async {
    final rows = await _lastDoseQuery(compoundId).get();
    return rows.isEmpty ? null : _doseFromRow(rows.single);
  }

  /// Reactive variant of [lastDoseFor]: a `readsFrom` on `doses` re-emits
  /// whenever a Dose for this Compound is logged/edited/deleted, so the
  /// prefill invalidates mechanically (mirrors the Future/Stream pairing used
  /// throughout this repository, e.g. [recentCompounds]/[watchRecentCompounds]).
  Stream<DoseRecord?> watchLastDose(String compoundId) {
    return _lastDoseQuery(compoundId).watch().map(
          (rows) => rows.isEmpty ? null : _doseFromRow(rows.single),
        );
  }

  SimpleSelectStatement<$DosesTable, DoseRow> _lastDoseQuery(
    String compoundId,
  ) {
    return _database.select(_database.doses)
      ..where(
        (row) => row.deletedAt.isNull() & row.compoundId.equals(compoundId),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.tookAt)])
      ..limit(1);
  }

  /// The ACTUAL logged `Dose`s for [compoundId] (any Protocol tag, or none —
  /// an ad-hoc `Effect` window over a single Compound), oldest
  /// first.
  Future<List<DoseRecord>> dosesForCompound(String compoundId) async {
    final rows = await (_database.select(_database.doses)
          ..where(
            (row) => row.deletedAt.isNull() & row.compoundId.equals(compoundId),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.tookAt)]))
        .get();
    return rows.map(_doseFromRow).toList(growable: false);
  }

  /// The ACTUAL logged `Dose`s TAGGED to [protocolId] (PROTOCOLS.md §1.4,
  ///), oldest first — the dose-overlay timeline's source for a
  /// `Protocol` window. An untagged Dose of a member `Compound` is
  /// EXCLUDED, even if logged during the Protocol's dates: the overlay reads
  /// the actual tag on the Dose, never infers it from the Compound/window.
  Future<List<DoseRecord>> dosesForProtocol(String protocolId) async {
    final rows = await (_database.select(_database.doses)
          ..where(
            (row) => row.deletedAt.isNull() & row.protocolId.equals(protocolId),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.tookAt)]))
        .get();
    return rows.map(_doseFromRow).toList(growable: false);
  }

  /// The derived `Protocol Day` for [localDate]: the day's `Dose`s grouped by
  /// their frozen local date, computed on read (nothing stored).
  Future<ProtocolDayRecord> protocolDay(ProtocolDayDate localDate) async {
    final rows = await _activeDoseQuery(
      (row) => row.localDate.equals(localDate.storageValue),
    ).get();
    final skipRows = await _activeProtocolSkipQuery(
      (row) => row.localDate.equals(localDate.storageValue),
    ).get();
    return _protocolDayFromRows(localDate, rows, skipRows);
  }

  /// Reactive variant of [protocolDay]: re-emits whenever any `Dose` changes,
  /// so the derived day-view invalidates mechanically (no recalculate path).
  /// The day's Doses are listed in clock order, then id
  /// ([_compareDosesByClock]): matching's order (D6 step 2) whenever every
  /// Dose's clock falls on the Protocol Day, so the day's log and the Planned
  /// list then take them in the same order.
  ///
  /// The day's Skips (D8) are read too, from a second watch combined with
  /// the Doses', so a Skip written or removed re-emits the day.
  Stream<ProtocolDayRecord> watchProtocolDay(ProtocolDayDate localDate) {
    return _combineLatest2(
      _activeDoseQuery(
        (row) => row.localDate.equals(localDate.storageValue),
      ).watch(),
      _activeProtocolSkipQuery(
        (row) => row.localDate.equals(localDate.storageValue),
      ).watch(),
      (List<DoseRow> rows, List<ProtocolSkipRow> skipRows) =>
          _protocolDayFromRows(localDate, rows, skipRows),
    );
  }

  SimpleSelectStatement<$CompoundsTable, CompoundRow> _activeCompoundQuery({
    Set<String>? ids,
  }) {
    return _database.select(_database.compounds)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (ids != null) {
          predicate = predicate & row.id.isIn(ids);
        }
        return predicate;
      })
      ..orderBy([
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  /// The non-archived Doses that [filter] keeps, in the day log's order
  /// (time, then id). The Protocol Day and the Consistency read
  /// (`ProtocolPlanRepository.watchConsistency`) both read Doses here, so
  /// they share one tombstone filter and one order.
  SimpleSelectStatement<$DosesTable, DoseRow> _activeDoseQuery(
    Expression<bool> Function($DosesTable row) filter,
  ) {
    return _database.select(_database.doses)
      ..where((row) => row.deletedAt.isNull() & filter(row))
      ..orderBy([
        (row) => OrderingTerm.asc(row.tookAt),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  /// The Skips that aren't tombstoned (D8) that [filter] keeps, ordered by
  /// id: matching's order (D8, step 3). The Protocol Day and the
  /// Consistency reads share it, so they share one tombstone filter.
  SimpleSelectStatement<$ProtocolSkipsTable, ProtocolSkipRow>
      _activeProtocolSkipQuery(
    Expression<bool> Function($ProtocolSkipsTable row) filter,
  ) {
    return _database.select(_database.protocolSkips)
      ..where((row) => row.deletedAt.isNull() & filter(row))
      ..orderBy([(row) => OrderingTerm.asc(row.id)]);
  }

  /// A stored Skip as the reads take it, or null for a row they can't read:
  /// a `local_date` that isn't a real `YYYY-MM-DD` date, or a
  /// `planned_local_time` that isn't `HH:MM`. The sync push stores a Skip
  /// as sent, so such a row can arrive from another writer, and a text
  /// range (`isBetweenValues`) can still match a malformed date. Dropping it
  /// keeps the Protocol Day and Consistency reads alive, and matches the
  /// server's `readPlanSkips`, so the app and the Agent read one Day Status.
  ProtocolSkipRecord? _protocolSkipFromRow(ProtocolSkipRow row) {
    final ProtocolDayDate localDate;
    try {
      localDate = ProtocolDayDate.parse(row.localDate);
    } on FormatException {
      return null;
    }
    final plannedLocalTime = row.plannedLocalTime;
    if (plannedLocalTime != null && !isPlanLocalTime(plannedLocalTime)) {
      return null;
    }
    return ProtocolSkipRecord(
      id: row.id,
      protocolId: row.protocolId,
      compoundId: row.compoundId,
      localDate: localDate,
      plannedLocalTime: plannedLocalTime,
    );
  }

  /// The day's Doses, sorted after the read into clock order, then id
  /// ([_compareDosesByClock]), which is matching's order (D6 step 2) whenever
  /// every Dose's clock falls on the Protocol Day. The query keeps its instant
  /// order, because a Dose's clock depends on its own frozen offset, which
  /// SQL doesn't apply; Doses logged at different offsets on one Protocol Day
  /// then read in clock order, not instant order.
  ProtocolDayRecord _protocolDayFromRows(
    ProtocolDayDate localDate,
    List<DoseRow> rows,
    List<ProtocolSkipRow> skipRows,
  ) {
    return ProtocolDayRecord(
      localDate: localDate,
      doses: rows.map(_doseFromRow).toList(growable: false)
        ..sort(_compareDosesByClock),
      skips: skipRows.map(_protocolSkipFromRow).nonNulls,
    );
  }

  CompoundRecord _compoundFromRow(CompoundRow row) {
    return CompoundRecord(
      id: row.id,
      name: row.name,
      // Curated registries are enforced on read too: a unit/route outside the
      // registry is rejected rather than silently surfaced.
      defaultUnit: doseUnitFromName(row.defaultUnit),
      defaultRoute: doseRouteFromName(row.defaultRoute),
      strength: CompoundStrength.tryParse(row.strength),
      isFavorite: row.isFavorite,
      purposeIds: _decodePurposeIds(row.purposeIds),
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  List<CompoundOptionRecord> _compoundOptionsFromRows(
    List<CompoundRow> rows,
  ) {
    return rows.map(_compoundOptionFromRow).toList(growable: false);
  }

  CompoundOptionRecord _compoundOptionFromRow(CompoundRow row) {
    return CompoundOptionRecord(id: row.id, name: row.name);
  }

  List<CompoundScheduleOptionRecord> _compoundScheduleOptionsFromRows(
    List<CompoundRow> rows,
  ) {
    return rows.map(_compoundScheduleOptionFromRow).toList(growable: false);
  }

  CompoundScheduleOptionRecord _compoundScheduleOptionFromRow(
    CompoundRow row,
  ) {
    return CompoundScheduleOptionRecord(
      id: row.id,
      name: row.name,
      defaultUnit: doseUnitFromName(row.defaultUnit),
      defaultRoute: doseRouteFromName(row.defaultRoute),
      isArchived: row.deletedAt != null,
      purposeIds: _decodePurposeIds(row.purposeIds),
    );
  }

  DoseRecord _doseFromRow(DoseRow row) {
    return DoseRecord(
      id: row.id,
      compoundId: row.compoundId,
      compoundName: row.compoundName,
      // The frozen strength snapshot re-parses to its structure so the resolved
      // active mass can be derived on read (PROTOCOLS.md §1.3).
      compoundStrength: CompoundStrength.tryParse(row.compoundStrength),
      amountValue: row.amountValue,
      amountEntered: row.amountEntered,
      unit: doseUnitFromName(row.unit),
      route: doseRouteFromName(row.route),
      tookAt: row.tookAt,
      timezone: row.timezone,
      localDate: ProtocolDayDate.parse(row.localDate),
      timezoneOffsetMinutes: row.timezoneOffsetMinutes,
      provenance: DoseProvenance.values.byName(row.provenance),
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      protocolId: row.protocolId,
      protocolName: row.protocolName,
    );
  }

  Future<CompoundRow> _requireCompoundRow(String id) async {
    final row = await (_database.select(_database.compounds)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Compound not found: $id.');
    }
    return row;
  }

  Future<DoseRow> _requireDoseRow(String id) async {
    final row = await (_database.select(_database.doses)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Dose not found: $id.');
    }
    return row;
  }

  // ---------------------------------------------------------------------
  // `Protocol`: a named course grouping one or more Compounds (a stack). A
  // MUTABLE PLAN: every write below touches only `protocols`,
  // `protocol_compounds`, `schedules` and `protocol_target_outcomes`, NEVER a
  // logged `Dose`.
  //
  // Schedules keep their history (Schedule Versions): every changed save
  // inserts a version row and none is ever edited, so an edit never rewrites
  // how past days read. "Today", which dates a version, is the device's local
  // date when the write happens; a caller may pass it explicitly, as an
  // Agent write does on the server.
  // ---------------------------------------------------------------------

  /// Creates a `Protocol` (one or more Compounds — a stack). One reversible
  /// Activity Log batch covering the Protocol row, every member row and each
  /// member's first Schedule Version, which applies from the Protocol's start
  /// (so a Protocol created today with a past start plans those past days).
  /// [today] defaults to the device's local date.
  Future<CreateProtocolResult> createProtocol(
    ProtocolDraft draft, {
    String actor = 'manual',
    String? batchId,
    ProtocolDayDate? today,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = await _createProtocol(
        draft,
        context,
        today: today ?? ProtocolDayDate.fromDateTime(context.timestamp),
      );
      return CreateProtocolResult(batchId: context.batchId, protocolId: id);
    });
  }

  /// Edits a `Protocol`'s name, bounds, Period and reminders flag, and
  /// reconciles its membership to exactly [ProtocolDraft.compoundIds]
  /// (added/removed/reordered) and each member's Schedule. Mutates the live
  /// Protocol plan ONLY — by design it never reads or writes a logged `Dose`.
  /// A Schedule that changed gets a new Schedule Version; one that didn't
  /// gets nothing. One reversible Activity Log batch. [today] defaults to the
  /// device's local date.
  Future<String> editProtocol(
    String protocolId,
    ProtocolDraft draft, {
    String actor = 'manual',
    String? batchId,
    ProtocolDayDate? today,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _editProtocol(
        protocolId,
        draft,
        context,
        today: today ?? ProtocolDayDate.fromDateTime(context.timestamp),
      );
      return context.batchId;
    });
  }

  /// Archives a `Protocol` (soft-delete via `deletedAt`, freezing the local
  /// date of the archive as `archived_on`): it drops from the active list but
  /// its history survives, its Schedule Versions stay, past days still count
  /// it up to and including that date, and this never cascades to a logged
  /// `Dose`. One reversible Activity Log batch. [today] defaults to the
  /// device's local date.
  Future<String> archiveProtocol(
    String protocolId, {
    String actor = 'manual',
    String? batchId,
    ProtocolDayDate? today,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      await _setProtocolDeletedAt(
        protocolId,
        context.timestamp,
        context,
        archivedOn: today ?? ProtocolDayDate.fromDateTime(context.timestamp),
      );
      return context.batchId;
    });
  }

  /// Whether the Protocol has history (D8): at least one Dose that isn't
  /// tombstoned is tagged to it, or is of one of its member Compounds
  /// (archived members included, undo-tombstoned ones not) with a local
  /// date from its start through the earliest of its end date and its
  /// archive date. Skips are never history. False for an unknown id.
  ///
  /// The editor reads it to offer Delete or Archive; [deleteProtocol]
  /// checks it again inside its transaction.
  Future<bool> protocolHasHistory(String protocolId) =>
      _protocolHasHistoryQuery(protocolId).getSingle();

  /// Reactive [protocolHasHistory]: re-emits on writes to `doses`,
  /// `protocols` and `protocol_compounds`, so a Dose synced in from another
  /// device turns Delete into Archive.
  Stream<bool> watchProtocolHasHistory(String protocolId) =>
      _protocolHasHistoryQuery(protocolId).watchSingle().distinct();

  /// D8's two conditions as two `EXISTS` over `doses` in one query. The
  /// member half joins through `doses_compound_id_index`; the tagged half
  /// scans one user's Doses, which are few, so no index is added. Dates are
  /// `YYYY-MM-DD` text, so text order is date order.
  Selectable<bool> _protocolHasHistoryQuery(String protocolId) {
    return _database.customSelect(
      '''
      SELECT (
        EXISTS (
          SELECT 1 FROM doses d
          WHERE d.deleted_at IS NULL AND d.protocol_id = ?1
        )
        OR EXISTS (
          SELECT 1 FROM protocols p
          INNER JOIN protocol_compounds m
            ON m.protocol_id = p.id
            AND (m.deleted_at IS NULL OR m.archived_on IS NOT NULL)
          INNER JOIN doses d ON d.compound_id = m.compound_id
          WHERE p.id = ?1
            AND d.deleted_at IS NULL
            AND d.local_date >= p.start_local_date
            AND (p.end_local_date IS NULL OR d.local_date <= p.end_local_date)
            AND (p.archived_on IS NULL OR d.local_date <= p.archived_on)
        )
      ) AS has_history
      ''',
      variables: [Variable<String>(protocolId)],
      readsFrom: {
        _database.doses,
        _database.protocols,
        _database.protocolCompounds,
      },
    ).map((row) => row.read<bool>('has_history'));
  }

  /// Deletes a Protocol with no history (D8): one `protocols` row written to
  /// the state undoing its creation leaves (`deleted_at` and `updated_at` =
  /// now, `archived_on` = null) and one Activity Log entry, in one
  /// transaction and one Batch. Not a cascading delete: no member, Schedule
  /// Version, target outcome or Dose changes, and every reader hides them
  /// through the tombstoned Protocol. `undoBatch` restores it exactly,
  /// archived or not.
  ///
  /// An archived Protocol with no history is accepted, and deleting it
  /// clears its `archived_on`, so its past days stop counting. Throws a
  /// [StateError] for an unknown id or one already deleted, and
  /// [ProtocolHasHistoryException] when [protocolHasHistory] is true inside
  /// the transaction. Returns the batch id.
  Future<String> deleteProtocol(
    String protocolId, {
    String actor = 'manual',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireProtocolRow(protocolId);
      if (before.deletedAt != null && before.archivedOn == null) {
        throw StateError('Protocol is deleted: $protocolId.');
      }
      if (await protocolHasHistory(protocolId)) {
        throw ProtocolHasHistoryException(protocolId);
      }
      await (_database.update(_database.protocols)
            ..where((row) => row.id.equals(protocolId)))
          .write(
        ProtocolsCompanion(
          archivedOn: const Value<String?>(null),
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireProtocolRow(protocolId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.protocolsTable,
        entityId: protocolId,
        beforeImage: _protocolImage(before),
        afterImage: _protocolImage(after),
      );
      return context.batchId;
    });
  }

  /// Lists active (non-archived) `Protocol`s with their ordered members (each
  /// carrying its optional `Schedule`) and declared target outcomes,
  /// newest-name order.
  Future<List<ProtocolRecord>> listProtocols() async {
    final protocolRows = await _activeProtocolQuery().get();
    final memberRows = await _activeProtocolCompoundQuery().get();
    final scheduleRows = await _activeScheduleQuery().get();
    final targetOutcomeRows = await _activeProtocolTargetOutcomeQuery().get();
    return _protocolsFromRows(
      protocolRows,
      memberRows,
      scheduleRows,
      targetOutcomeRows,
    );
  }

  /// Lists active `Protocol` row summaries for the Protocol landing screen.
  /// Schedules and target outcomes are loaded only by detail/edit reads.
  Future<List<ProtocolSummaryRecord>> listProtocolSummaries() async {
    final protocolRows = await _activeProtocolQuery().get();
    final memberRows = await _activeProtocolCompoundQuery().get();
    return _protocolSummariesFromRows(protocolRows, memberRows);
  }

  /// Lists active `Protocol` tag options for Dose logging. This deliberately
  /// reads only the Protocol row identity needed for the Dose's self-described
  /// optional tag; membership, Schedules, and target outcomes are detail reads.
  Future<List<ProtocolOptionRecord>> listProtocolOptions() async {
    final protocolRows = await _activeProtocolQuery().get();
    return _protocolOptionsFromRows(protocolRows);
  }

  /// Reactive variant of [listProtocolOptions]. It emits only when the visible
  /// tag option set changes, so plan-detail edits do not rebuild Dose logging.
  Stream<List<ProtocolOptionRecord>> watchProtocolOptions() {
    return _activeProtocolQuery()
        .watch()
        .map(_protocolOptionsFromRows)
        .distinct(_sameProtocolOptionRecords);
  }

  /// Lists active `Protocol` options for the Effect source picker. This carries
  /// the target outcomes needed to seed Effect selections, while intentionally
  /// excluding Protocol members and Schedules.
  Future<List<ProtocolEffectOptionRecord>> listProtocolEffectOptions() async {
    final protocolRows = await _activeProtocolQuery().get();
    final targetOutcomeRows = await _activeProtocolTargetOutcomeQuery().get();
    return _protocolEffectOptionsFromRows(protocolRows, targetOutcomeRows);
  }

  /// Reactive variant of [listProtocolEffectOptions]. It re-emits when a
  /// Protocol's visible identity or declared target outcomes change, not when
  /// membership/Schedule plan details change.
  Stream<List<ProtocolEffectOptionRecord>> watchProtocolEffectOptions() {
    late final StreamSubscription<List<ProtocolRow>> protocolSubscription;
    late final StreamSubscription<List<ProtocolTargetOutcomeRow>>
        targetOutcomeSubscription;
    final controller = StreamController<List<ProtocolEffectOptionRecord>>();
    List<ProtocolRow>? latestProtocols;
    List<ProtocolTargetOutcomeRow>? latestTargetOutcomes;
    List<ProtocolEffectOptionRecord>? lastEmitted;

    void emitIfReady() {
      final protocolRows = latestProtocols;
      final targetOutcomeRows = latestTargetOutcomes;
      if (protocolRows == null || targetOutcomeRows == null) {
        return;
      }

      final next = _protocolEffectOptionsFromRows(
        protocolRows,
        targetOutcomeRows,
      );
      if (lastEmitted != null &&
          _sameProtocolEffectOptionRecords(lastEmitted!, next)) {
        return;
      }
      lastEmitted = next;
      controller.add(next);
    }

    controller.onListen = () {
      protocolSubscription = _activeProtocolQuery().watch().listen(
        (rows) {
          latestProtocols = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      targetOutcomeSubscription =
          _activeProtocolTargetOutcomeQuery().watch().listen(
        (rows) {
          latestTargetOutcomes = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      await protocolSubscription.cancel();
      await targetOutcomeSubscription.cancel();
    };

    return controller.stream;
  }

  /// Reactive variant of [listProtocolSummaries]. It emits when a Protocol row
  /// or ordered membership changes, not when Schedule or target-outcome detail
  /// changes.
  Stream<List<ProtocolSummaryRecord>> watchProtocolSummaries() {
    late final StreamSubscription<List<ProtocolRow>> protocolSubscription;
    late final StreamSubscription<List<ProtocolCompoundRow>> memberSubscription;
    final controller = StreamController<List<ProtocolSummaryRecord>>();
    List<ProtocolRow>? latestProtocols;
    List<ProtocolCompoundRow>? latestMembers;
    List<ProtocolSummaryRecord>? lastEmitted;

    void emitIfReady() {
      final protocolRows = latestProtocols;
      final memberRows = latestMembers;
      if (protocolRows == null || memberRows == null) {
        return;
      }

      final next = _protocolSummariesFromRows(protocolRows, memberRows);
      if (lastEmitted != null &&
          _sameProtocolSummaryRecords(lastEmitted!, next)) {
        return;
      }
      lastEmitted = next;
      controller.add(next);
    }

    controller.onListen = () {
      protocolSubscription = _activeProtocolQuery().watch().listen(
        (rows) {
          latestProtocols = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      memberSubscription = _activeProtocolCompoundQuery().watch().listen(
        (rows) {
          latestMembers = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      await protocolSubscription.cancel();
      await memberSubscription.cancel();
    };

    return controller.stream;
  }

  /// Reactive variant of [listProtocols]: re-emits whenever a `Protocol`, its
  /// membership, a member's `Schedule`, or its target outcomes change.
  Stream<List<ProtocolRecord>> watchProtocols() {
    late final StreamSubscription<List<ProtocolRow>> protocolSubscription;
    late final StreamSubscription<List<ProtocolCompoundRow>> memberSubscription;
    late final StreamSubscription<List<ScheduleRow>> scheduleSubscription;
    late final StreamSubscription<List<ProtocolTargetOutcomeRow>>
        targetOutcomeSubscription;
    final controller = StreamController<List<ProtocolRecord>>();
    List<ProtocolRow>? latestProtocols;
    List<ProtocolCompoundRow>? latestMembers;
    List<ScheduleRow>? latestSchedules;
    List<ProtocolTargetOutcomeRow>? latestTargetOutcomes;

    void emitIfReady() {
      final protocolRows = latestProtocols;
      final memberRows = latestMembers;
      final scheduleRows = latestSchedules;
      final targetOutcomeRows = latestTargetOutcomes;
      if (protocolRows == null ||
          memberRows == null ||
          scheduleRows == null ||
          targetOutcomeRows == null) {
        return;
      }
      controller.add(
        _protocolsFromRows(
          protocolRows,
          memberRows,
          scheduleRows,
          targetOutcomeRows,
        ),
      );
    }

    controller.onListen = () {
      protocolSubscription = _activeProtocolQuery().watch().listen(
        (rows) {
          latestProtocols = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      memberSubscription = _activeProtocolCompoundQuery().watch().listen(
        (rows) {
          latestMembers = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      scheduleSubscription = _activeScheduleQuery().watch().listen(
        (rows) {
          latestSchedules = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      targetOutcomeSubscription =
          _activeProtocolTargetOutcomeQuery().watch().listen(
        (rows) {
          latestTargetOutcomes = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      await protocolSubscription.cancel();
      await memberSubscription.cancel();
      await scheduleSubscription.cancel();
      await targetOutcomeSubscription.cancel();
    };

    return controller.stream;
  }

  /// Reactive detail stream for one active `Protocol`. This powers selected
  /// read paths (like the `Effect` view) without subscribing to every Protocol
  /// plan and every Schedule in the library.
  Stream<ProtocolRecord?> watchProtocol(String id) {
    late final StreamSubscription<List<ProtocolRow>> protocolSubscription;
    late final StreamSubscription<List<ProtocolCompoundRow>> memberSubscription;
    StreamSubscription<List<ScheduleRow>>? scheduleSubscription;
    late final StreamSubscription<List<ProtocolTargetOutcomeRow>>
        targetOutcomeSubscription;
    final controller = StreamController<ProtocolRecord?>();
    List<ProtocolRow>? latestProtocols;
    List<ProtocolCompoundRow>? latestMembers;
    List<ScheduleRow>? latestSchedules;
    List<ProtocolTargetOutcomeRow>? latestTargetOutcomes;
    var subscribedScheduleMemberIds = const <String>{};
    ProtocolRecord? lastEmitted;
    var emittedNull = false;

    void addIfChanged(ProtocolRecord? protocol) {
      if (protocol == null) {
        if (emittedNull && lastEmitted == null) {
          return;
        }
        emittedNull = true;
        lastEmitted = null;
        controller.add(null);
        return;
      }

      if (_sameProtocolRecord(lastEmitted, protocol)) {
        return;
      }
      emittedNull = false;
      lastEmitted = protocol;
      controller.add(protocol);
    }

    void emitIfReady() {
      final protocolRows = latestProtocols;
      if (protocolRows == null) {
        return;
      }
      if (protocolRows.isEmpty) {
        addIfChanged(null);
        return;
      }

      final memberRows = latestMembers;
      final scheduleRows = latestSchedules;
      final targetOutcomeRows = latestTargetOutcomes;
      if (memberRows == null ||
          scheduleRows == null ||
          targetOutcomeRows == null) {
        return;
      }

      addIfChanged(
        _protocolsFromRows(
          protocolRows,
          memberRows,
          scheduleRows,
          targetOutcomeRows,
        ).single,
      );
    }

    void subscribeToSchedules(List<ProtocolCompoundRow> memberRows) {
      final nextIds = memberRows.map((row) => row.id).toSet();
      if (_sameStringSet(nextIds, subscribedScheduleMemberIds) &&
          scheduleSubscription != null) {
        return;
      }

      subscribedScheduleMemberIds = nextIds;
      latestSchedules = null;
      unawaited(scheduleSubscription?.cancel());
      scheduleSubscription = null;
      if (nextIds.isEmpty) {
        latestSchedules = const <ScheduleRow>[];
        emitIfReady();
        return;
      }

      scheduleSubscription = _activeScheduleQuery(
        protocolCompoundIds: nextIds,
      ).watch().listen(
        (rows) {
          if (!_sameStringSet(nextIds, subscribedScheduleMemberIds)) {
            return;
          }
          latestSchedules = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    }

    controller.onListen = () {
      protocolSubscription = _activeProtocolQuery(id: id).watch().listen(
        (rows) {
          latestProtocols = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      memberSubscription = _activeProtocolCompoundQuery(
        protocolId: id,
      ).watch().listen(
        (rows) {
          latestMembers = rows;
          subscribeToSchedules(rows);
          emitIfReady();
        },
        onError: controller.addError,
      );
      targetOutcomeSubscription = _activeProtocolTargetOutcomeQuery(
        protocolId: id,
      ).watch().listen(
        (rows) {
          latestTargetOutcomes = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () async {
      await protocolSubscription.cancel();
      await memberSubscription.cancel();
      await scheduleSubscription?.cancel();
      await targetOutcomeSubscription.cancel();
    };

    return controller.stream;
  }

  Future<String> _createProtocol(
    ProtocolDraft draft,
    WriteContext context, {
    required ProtocolDayDate today,
  }) async {
    final name = validateProtocolName(draft.name);
    final compoundIds = validateProtocolMembership(draft.compoundIds);
    final compoundRows = await _requireActiveCompoundRows(compoundIds);
    final targetOutcomes = validateProtocolTargetOutcomes(
      draft.targetOutcomes,
    );
    await _requireActiveMetricRows(_metricIdsOf(targetOutcomes));
    final start = draft.startLocalDate;
    final period = _validatedPeriodColumn(draft, start);

    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.protocols).insert(
          ProtocolsCompanion.insert(
            id: id,
            name: name,
            startLocalDate: start.storageValue,
            endLocalDate: Value<String?>(draft.endLocalDate?.storageValue),
            period: Value<String?>(period),
            remindersEnabled: Value<bool>(draft.remindersEnabled),
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireProtocolRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.protocolsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _protocolImage(after),
    );

    for (var index = 0; index < compoundRows.length; index += 1) {
      final compoundId = compoundRows[index].id;
      final memberId = await _insertProtocolMember(
        protocolId: id,
        compoundId: compoundId,
        position: index,
        context: context,
      );
      // A member created with its Protocol plans from the Protocol's start.
      await _reconcileSchedule(
        memberId,
        draft.schedulesByCompoundId[compoundId],
        context,
        protocolStart: start,
        firstVersionFrom: start,
        today: today,
      );
    }

    await _replaceProtocolTargetOutcomes(id, targetOutcomes, context);

    return id;
  }

  Future<void> _editProtocol(
    String protocolId,
    ProtocolDraft draft,
    WriteContext context, {
    required ProtocolDayDate today,
  }) async {
    final before = await _requireProtocolRow(protocolId);
    if (before.deletedAt != null) {
      throw StateError('Protocol is archived: $protocolId.');
    }
    final name = validateProtocolName(draft.name);
    final compoundIds = validateProtocolMembership(draft.compoundIds);
    final compoundRows = await _requireEditedMemberCompoundRows(
      protocolId,
      compoundIds,
    );
    final targetOutcomes = validateProtocolTargetOutcomes(
      draft.targetOutcomes,
    );
    await _requireActiveMetricRows(_metricIdsOf(targetOutcomes));
    final start = draft.startLocalDate;
    final period = _validatedPeriodColumn(draft, start);
    final endLocalDate = draft.endLocalDate?.storageValue;

    if (before.name != name ||
        before.startLocalDate != start.storageValue ||
        before.endLocalDate != endLocalDate ||
        _canonicalPeriodColumn(before.period, start) != period ||
        before.remindersEnabled != draft.remindersEnabled) {
      await (_database.update(_database.protocols)
            ..where((row) => row.id.equals(protocolId)))
          .write(
        ProtocolsCompanion(
          name: Value<String>(name),
          startLocalDate: Value<String>(start.storageValue),
          endLocalDate: Value<String?>(endLocalDate),
          period: Value<String?>(period),
          remindersEnabled: Value<bool>(draft.remindersEnabled),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireProtocolRow(protocolId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.protocolsTable,
        entityId: protocolId,
        beforeImage: _protocolImage(before),
        afterImage: _protocolImage(after),
      );
    }

    final previousStart = ProtocolDayDate.parse(before.startLocalDate);
    if (previousStart != start) {
      await _redateVersionsForStartMove(
        protocolId,
        previousStart: previousStart,
        start: start,
        context: context,
      );
    }

    await _replaceProtocolMembers(
      protocolId,
      compoundRows.map((row) => row.id).toList(growable: false),
      draft.schedulesByCompoundId,
      context,
      protocolStart: start,
      today: today,
    );

    await _replaceProtocolTargetOutcomes(protocolId, targetOutcomes, context);
  }

  /// The `period` column for [draft]: its cycle anchor moved to [start] when
  /// the anchor was left at its default, judged by the shared plan validator
  /// (D7 `cycle_lengths`, `bounds_order`, the Pause checks) together with the
  /// bounds, and null when there is no cycle and no Pause.
  String? _validatedPeriodColumn(
    ProtocolDraft draft,
    ProtocolDayDate start,
  ) {
    final period = _normalizedPeriod(draft.period, start);
    validateProtocolPeriod(
      startLocalDate: start,
      endLocalDate: draft.endLocalDate,
      period: period?.toJson(),
    ).throwIfRejected();
    return period == null ? null : jsonEncode(period.toJson());
  }

  Future<void> _setProtocolDeletedAt(
    String protocolId,
    DateTime deletedAt,
    WriteContext context, {
    required ProtocolDayDate archivedOn,
  }) async {
    final before = await _requireProtocolRow(protocolId);
    // Archiving again would re-date the frozen `archived_on` and reclassify
    // past days; an archived Protocol is never edited (D1).
    if (before.deletedAt != null) {
      throw StateError('Protocol is archived: $protocolId.');
    }
    await (_database.update(_database.protocols)
          ..where((row) => row.id.equals(protocolId)))
        .write(
      ProtocolsCompanion(
        archivedOn: Value<String?>(archivedOn.storageValue),
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(deletedAt),
      ),
    );

    final after = await _requireProtocolRow(protocolId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.protocolsTable,
      entityId: protocolId,
      beforeImage: _protocolImage(before),
      afterImage: _protocolImage(after),
    );
  }

  Future<String> _insertProtocolMember({
    required String protocolId,
    required String compoundId,
    required int position,
    required WriteContext context,
  }) async {
    final memberId = _repositories._ids.create(context.timestamp);
    await _database.into(_database.protocolCompounds).insert(
          ProtocolCompoundsCompanion.insert(
            id: memberId,
            protocolId: protocolId,
            compoundId: compoundId,
            position: position,
            updatedAt: context.timestamp,
          ),
        );
    final member = await _requireProtocolCompoundRow(memberId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.protocolCompoundsTable,
      entityId: memberId,
      beforeImage: null,
      afterImage: _protocolCompoundImage(member),
    );
    return memberId;
  }

  /// Reconciles a `Protocol`'s membership to exactly [compoundIds] (mirrors
  /// `_replaceRoutineExerciseGroupMembers`): removed members are archived,
  /// new ones inserted, and kept ones repositioned in place.
  /// [schedulesByCompoundId] reconciles each KEPT/NEW member's optional
  /// `Schedule` too, regardless of whether its position changed.
  ///
  /// A removed member's archive (`deleted_at`, plus `archived_on` frozen as
  /// [today]) is the one record of the removal: its Schedule Versions stay
  /// as they are, and on the archive day its planned doses count only if a
  /// Dose fills them (D8). A member added while the Protocol's start is
  /// still ahead plans from the start; one added to a Protocol that has
  /// already started plans from [today], so its past days don't turn into
  /// "Not logged".
  Future<void> _replaceProtocolMembers(
    String protocolId,
    List<String> compoundIds,
    Map<String, ScheduleDraft?> schedulesByCompoundId,
    WriteContext context, {
    required ProtocolDayDate protocolStart,
    required ProtocolDayDate today,
  }) async {
    final activeRows = await _activeProtocolCompoundQuery(
      protocolId: protocolId,
    ).get();
    final activeByCompoundId = <String, ProtocolCompoundRow>{
      for (final row in activeRows) row.compoundId: row,
    };
    final targetIds = compoundIds.toSet();

    for (final row in activeRows) {
      if (!targetIds.contains(row.compoundId)) {
        await (_database.update(_database.protocolCompounds)
              ..where((table) => table.id.equals(row.id)))
            .write(
          ProtocolCompoundsCompanion(
            archivedOn: Value<String?>(today.storageValue),
            updatedAt: Value<DateTime>(context.timestamp),
            deletedAt: Value<DateTime?>(context.timestamp),
          ),
        );
        final after = await _requireProtocolCompoundRow(row.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolCompoundsTable,
          entityId: row.id,
          beforeImage: _protocolCompoundImage(row),
          afterImage: _protocolCompoundImage(after),
        );
      }
    }

    final newMemberFrom =
        protocolStart.compareTo(today) > 0 ? protocolStart : today;
    for (var index = 0; index < compoundIds.length; index += 1) {
      final compoundId = compoundIds[index];
      final existing = activeByCompoundId[compoundId];
      final desiredSchedule = schedulesByCompoundId[compoundId];
      if (existing == null) {
        final memberId = await _insertProtocolMember(
          protocolId: protocolId,
          compoundId: compoundId,
          position: index,
          context: context,
        );
        await _reconcileSchedule(
          memberId,
          desiredSchedule,
          context,
          protocolStart: protocolStart,
          firstVersionFrom: newMemberFrom,
          today: today,
        );
        continue;
      }

      if (existing.position != index) {
        await (_database.update(_database.protocolCompounds)
              ..where((table) => table.id.equals(existing.id)))
            .write(
          ProtocolCompoundsCompanion(
            position: Value<int>(index),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireProtocolCompoundRow(existing.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolCompoundsTable,
          entityId: existing.id,
          beforeImage: _protocolCompoundImage(existing),
          afterImage: _protocolCompoundImage(after),
        );
      }

      await _reconcileSchedule(
        existing.id,
        desiredSchedule,
        context,
        protocolStart: protocolStart,
        firstVersionFrom: newMemberFrom,
        today: today,
      );
    }
  }

  /// Reconciles ONE member's `Schedule` to [desired] by inserting a Schedule
  /// Version only when it changed (D1). Versions are never edited in place.
  ///
  /// - A member with no versions gets its first one, dated
  ///   [firstVersionFrom]; a null [desired] then inserts nothing.
  /// - Otherwise [desired] is compared with the member's current version
  ///   (the latest `effective_from`, then the larger id), which is the one in
  ///   effect on the date a new version would take. An unchanged save
  ///   inserts nothing; a null [desired] means "no Schedule" and compares as
  ///   an `unscheduled` rule.
  /// - A changed save is dated `max(today, the latest effective_from)`, so it
  ///   takes effect that same day and can never land behind an existing
  ///   version and be hidden by it.
  ///
  /// The draft is stored normalized: times and weekdays sorted, a default
  /// every-N anchor at [protocolStart], and no amount for an `as_needed` or
  /// `unscheduled` rule. It is then judged by the shared plan validator
  /// (`validateScheduleRule`), whose `amount_required` runs the SAME
  /// two-tier Dose validator as a logged `Dose` on the planned amount; a
  /// hard-reject throws before anything persists. Purely plan-layer: never
  /// reads or writes a logged `Dose`.
  Future<void> _reconcileSchedule(
    String protocolCompoundId,
    ScheduleDraft? desired,
    WriteContext context, {
    required ProtocolDayDate protocolStart,
    required ProtocolDayDate firstVersionFrom,
    required ProtocolDayDate today,
  }) async {
    final versions = await _activeScheduleQuery(
      protocolCompoundId: protocolCompoundId,
    ).get();
    if (versions.isEmpty && desired == null) {
      return;
    }

    final next = _normalizedScheduleVersion(
      desired ?? const ScheduleDraft(rule: UnscheduledScheduleRule()),
      protocolStart,
    );
    validateScheduleRule(
      next.rule.toJson(),
      amountValue: next.amount.amountValue,
      amountEntered: next.amount.amountEntered,
      unit: next.amount.unit?.name,
      route: next.amount.route?.name,
    ).throwIfRejected();

    final ProtocolDayDate effectiveFrom;
    if (versions.isEmpty) {
      effectiveFrom = firstVersionFrom;
    } else {
      final current = _currentScheduleRow(versions)!;
      if (_sameScheduleVersion(current, next, protocolStart: protocolStart)) {
        return;
      }
      final latest = ProtocolDayDate.parse(current.effectiveFrom);
      effectiveFrom = latest.compareTo(today) > 0 ? latest : today;
    }

    await _insertScheduleVersion(
      protocolCompoundId,
      effectiveFrom: effectiveFrom,
      version: next,
      context: context,
    );
  }

  /// Moving a Protocol's start EARLIER inserts re-dated Schedule Version
  /// copies, so versions are still never edited (D1); moving it later
  /// inserts nothing, because the version that applies on the new start is
  /// already the latest one dated on or before it, and the dates before the
  /// new start read `outside`.
  ///
  /// On an earlier move, every member row of the Protocol whose earliest
  /// version is dated on or before [previousStart] and after [start] gets a
  /// copy of that version (the one in effect on its first date), dated from
  /// [start], so it plans the new days. That includes archived members,
  /// which were part of the course from its start and still cover those
  /// days up to their `archived_on`, and so a member this same save removes:
  /// this runs before the save's member changes, from the rows and versions
  /// stored before it. It excludes:
  ///
  /// - rows tombstoned by undo (`deleted_at` without `archived_on`), which
  ///   never existed;
  /// - members with no versions, which already cover every date;
  /// - members whose earliest version is after [previousStart]: a Compound
  ///   added mid-course keeps its own first date, so the days before it was
  ///   added don't turn into "Not logged";
  /// - members removed before they planned anything: a stored `archived_on`
  ///   before the earliest version, such as a member added while the start
  ///   was still ahead and removed before it came. A copy would turn days
  ///   that were never in its plan into "Not logged". `archived_on` is read
  ///   as stored before the save, so a member this same save removes still
  ///   gets its copy. The server's `finalizeProtocolPlanRows` skips exactly
  ///   the same members.
  ///
  /// A copy is dated before every version its member has, and the save's
  /// own edits on or after the latest, so a copy never shares a date with an
  /// edit ("No ties"). A default anchor needs no rewriting, since it is read
  /// as the start (D4); the copy still stores [start] there, as every app
  /// write stores the start of the save.
  Future<void> _redateVersionsForStartMove(
    String protocolId, {
    required ProtocolDayDate previousStart,
    required ProtocolDayDate start,
    required WriteContext context,
  }) async {
    if (start.compareTo(previousStart) >= 0) {
      return;
    }
    final members = await _plannedProtocolCompoundQuery(
      protocolId: protocolId,
    ).get();
    if (members.isEmpty) {
      return;
    }
    final versionsByMember = <String, List<ScheduleRow>>{};
    for (final row in await _activeScheduleQuery(
      protocolCompoundIds: members.map((member) => member.id).toSet(),
    ).get()) {
      versionsByMember.putIfAbsent(row.protocolCompoundId, () => []).add(row);
    }
    for (final member in members) {
      // Versions come in D1's order, so the first is the earliest.
      final versions = versionsByMember[member.id];
      if (versions == null) {
        continue;
      }
      final firstDate = ProtocolDayDate.parse(versions.first.effectiveFrom);
      if (firstDate.compareTo(previousStart) > 0 ||
          firstDate.compareTo(start) <= 0) {
        continue;
      }
      // A member removed before it planned anything: its stored
      // `archived_on` is before its earliest version, so it planned no day
      // and was never planned from the old start (D1).
      final archivedOn = member.archivedOn;
      if (archivedOn != null &&
          ProtocolDayDate.parse(archivedOn).compareTo(firstDate) < 0) {
        continue;
      }
      final copy = _scheduleVersionFromRow(
        _scheduleRowInEffectOn(versions, firstDate)!,
      );
      await _insertScheduleVersion(
        member.id,
        effectiveFrom: start,
        version: (
          rule: _mapRule(
            copy.rule,
            days: (days) => scheduleDaysFromStart(days, start),
          ),
          amount: copy.amount,
        ),
        context: context,
      );
    }
  }

  Future<void> _insertScheduleVersion(
    String protocolCompoundId, {
    required ProtocolDayDate effectiveFrom,
    required _StoredScheduleVersion version,
    required WriteContext context,
  }) async {
    final scheduleId = _repositories._ids.create(context.timestamp);
    await _database.into(_database.schedules).insert(
          SchedulesCompanion.insert(
            id: scheduleId,
            protocolCompoundId: protocolCompoundId,
            effectiveFrom: effectiveFrom.storageValue,
            rule: jsonEncode(version.rule.toJson()),
            doseAmountValue: Value<double?>(version.amount.amountValue),
            doseAmountEntered: Value<String?>(version.amount.amountEntered),
            doseUnit: Value<String?>(version.amount.unit?.name),
            route: Value<String?>(version.amount.route?.name),
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireScheduleRow(scheduleId);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.schedulesTable,
      entityId: scheduleId,
      beforeImage: null,
      afterImage: _scheduleImage(after),
    );
  }

  /// [draft] as it is stored (D7): times and weekdays sorted, an every-N
  /// anchor left at its default moved to [protocolStart], the entered amount
  /// trimmed, and no amount at all for a rule that plans nothing.
  _StoredScheduleVersion _normalizedScheduleVersion(
    ScheduleDraft draft,
    ProtocolDayDate protocolStart,
  ) {
    // Times and weekdays in stored (sorted) order (D7): the codecs and
    // validators accept any order; the writers sort.
    final rule = _mapRule(
      draft.rule,
      days: (days) => scheduleDaysFromStart(
        switch (days) {
          WeekdayScheduleDays(:final weekdays) =>
            WeekdayScheduleDays(List<int>.of(weekdays)..sort()),
          _ => days,
        },
        protocolStart,
      ),
      times: (times) => List<String>.of(times)..sort(),
    );
    return switch (rule) {
      AsNeededScheduleRule() || UnscheduledScheduleRule() => (
          rule: rule,
          amount: PlanAmount.none,
        ),
      TimedScheduleRule() || UntimedScheduleRule() => (
          rule: rule,
          amount: PlanAmount(
            amountValue: draft.doseAmountValue,
            amountEntered: _normalizeOptionalText(draft.doseAmountEntered),
            unit: draft.doseUnit,
            route: draft.route,
          ),
        ),
    };
  }

  /// [rule] with its days mapped through [days] and its times through
  /// [times]; a rule with no days (as needed, unscheduled) is unchanged.
  ScheduleRule _mapRule(
    ScheduleRule rule, {
    required ScheduleDays Function(ScheduleDays days) days,
    List<String> Function(List<String> times)? times,
  }) {
    return switch (rule) {
      TimedScheduleRule() => TimedScheduleRule(
          days: days(rule.days),
          times: times == null ? rule.times : times(rule.times),
        ),
      UntimedScheduleRule() =>
        UntimedScheduleRule(days: days(rule.days), count: rule.count),
      _ => rule,
    };
  }

  /// [period] as it is stored: null when it has no cycle and no Pause, and a
  /// cycle anchor that was left at its default moved to [start] (D1).
  ProtocolPeriod? _normalizedPeriod(
    ProtocolPeriod? period,
    ProtocolDayDate start,
  ) {
    if (period == null || (period.cycle == null && period.pauses.isEmpty)) {
      return null;
    }
    final cycle = protocolCycleFromStart(period.cycle, start);
    return identical(cycle, period.cycle)
        ? period
        : ProtocolPeriod(cycle: cycle, pauses: period.pauses);
  }

  /// Whether [row] stores [version]. The rule is compared decoded, never as
  /// stored text: a version an Agent wrote reaches the device from the
  /// server's jsonb with its keys in another order, and must still read as
  /// unchanged (D1: a save that changes nothing inserts nothing).
  ///
  /// The stored date of a default every-N anchor is ignored: it is never
  /// read, because a default anchor plans from the Protocol's start (D4).
  /// Both sides read it as [protocolStart], so after a start move, which
  /// writes nothing on a later move, an unchanged save still inserts
  /// nothing.
  bool _sameScheduleVersion(
    ScheduleRow row,
    _StoredScheduleVersion version, {
    required ProtocolDayDate protocolStart,
  }) {
    String comparable(ScheduleRule rule) => jsonEncode(
          _mapRule(
            rule,
            days: (days) => scheduleDaysFromStart(days, protocolStart),
          ).toJson(),
        );
    return comparable(ScheduleRule.fromJson(jsonDecode(row.rule))) ==
            comparable(version.rule) &&
        row.doseAmountValue == version.amount.amountValue &&
        row.doseAmountEntered == version.amount.amountEntered &&
        row.doseUnit == version.amount.unit?.name &&
        row.route == version.amount.route?.name;
  }

  _StoredScheduleVersion _scheduleVersionFromRow(ScheduleRow row) {
    final record = _scheduleRecordFromRow(row);
    return (rule: record.rule, amount: record.amount);
  }

  /// Reconciles a `Protocol`'s declared target outcomes to exactly [outcomes]
  /// (mirrors [_replaceProtocolMembers]): outcomes no longer present
  /// are tombstoned, new ones inserted, and kept ones repositioned in place.
  /// [outcomes] must already be validated ([validateProtocolTargetOutcomes])
  /// and its Metric ids confirmed active ([_requireActiveMetricRows]). Purely
  /// plan-layer: never reads or writes a logged `Dose`, and computes NO
  /// `Effect` (that analysis is a later M29 slice).
  Future<void> _replaceProtocolTargetOutcomes(
    String protocolId,
    List<ProtocolTargetOutcomeDraft> outcomes,
    WriteContext context,
  ) async {
    final activeRows = await _activeProtocolTargetOutcomeQuery(
      protocolId: protocolId,
    ).get();
    final activeByKey = <String, ProtocolTargetOutcomeRow>{
      for (final row in activeRows)
        protocolTargetOutcomeKey(row.kind, row.metricId): row,
    };
    final desiredKeys = <String>{
      for (final outcome in outcomes)
        protocolTargetOutcomeKey(outcome.kind.name, outcome.metricId),
    };

    for (final row in activeRows) {
      final key = protocolTargetOutcomeKey(row.kind, row.metricId);
      if (!desiredKeys.contains(key)) {
        await (_database.update(_database.protocolTargetOutcomes)
              ..where((table) => table.id.equals(row.id)))
            .write(
          ProtocolTargetOutcomesCompanion(
            updatedAt: Value<DateTime>(context.timestamp),
            deletedAt: Value<DateTime?>(context.timestamp),
          ),
        );
        final after = await _requireProtocolTargetOutcomeRow(row.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolTargetOutcomesTable,
          entityId: row.id,
          beforeImage: _protocolTargetOutcomeImage(row),
          afterImage: _protocolTargetOutcomeImage(after),
        );
      }
    }

    for (var index = 0; index < outcomes.length; index += 1) {
      final outcome = outcomes[index];
      final key = protocolTargetOutcomeKey(outcome.kind.name, outcome.metricId);
      final existing = activeByKey[key];
      if (existing == null) {
        final outcomeId = _repositories._ids.create(context.timestamp);
        await _database.into(_database.protocolTargetOutcomes).insert(
              ProtocolTargetOutcomesCompanion.insert(
                id: outcomeId,
                protocolId: protocolId,
                kind: outcome.kind.name,
                metricId: Value<String?>(outcome.metricId),
                position: index,
                updatedAt: context.timestamp,
              ),
            );
        final after = await _requireProtocolTargetOutcomeRow(outcomeId);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolTargetOutcomesTable,
          entityId: outcomeId,
          beforeImage: null,
          afterImage: _protocolTargetOutcomeImage(after),
        );
        continue;
      }

      if (existing.position != index) {
        await (_database.update(_database.protocolTargetOutcomes)
              ..where((table) => table.id.equals(existing.id)))
            .write(
          ProtocolTargetOutcomesCompanion(
            position: Value<int>(index),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireProtocolTargetOutcomeRow(existing.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolTargetOutcomesTable,
          entityId: existing.id,
          beforeImage: _protocolTargetOutcomeImage(existing),
          afterImage: _protocolTargetOutcomeImage(after),
        );
      }
    }
  }

  /// Resolves + hard-rejects any [compoundIds] that doesn't reference an
  /// active (non-archived) catalogue `Compound`, in the given order.
  Future<List<CompoundRow>> _requireActiveCompoundRows(
    List<String> compoundIds,
  ) async {
    final rows = await (_database.select(_database.compounds)
          ..where(
            (row) => row.deletedAt.isNull() & row.id.isIn(compoundIds),
          ))
        .get();
    final rowsById = <String, CompoundRow>{
      for (final row in rows) row.id: row,
    };
    if (!compoundIds.every(rowsById.containsKey)) {
      throw ArgumentError.value(
        compoundIds,
        'compoundIds',
        'A Protocol must reference active catalogue Compounds.',
      );
    }
    return <CompoundRow>[for (final id in compoundIds) rowsById[id]!];
  }

  /// The Compound rows for an edited Protocol's [compoundIds], in the given
  /// order, which [_replaceProtocolMembers] takes member positions from.
  ///
  /// An id that is already a live member may name an archived Compound; an id
  /// being added must name an active one. The planner keeps planning a member
  /// whose Compound was archived, so demanding an active Compound of every
  /// member would make such a Protocol impossible to save at all.
  Future<List<CompoundRow>> _requireEditedMemberCompoundRows(
    String protocolId,
    List<String> compoundIds,
  ) async {
    final memberRows = await _activeProtocolCompoundQuery(
      protocolId: protocolId,
    ).get();
    final liveMemberIds = <String>{
      for (final row in memberRows) row.compoundId,
    };
    final addedRows = await _requireActiveCompoundRows(<String>[
      for (final id in compoundIds)
        if (!liveMemberIds.contains(id)) id,
    ]);
    final keptIds = compoundIds.where(liveMemberIds.contains);
    final keptRows = await (_database.select(_database.compounds)
          ..where((row) => row.id.isIn(keptIds)))
        .get();
    final rowsById = <String, CompoundRow>{
      for (final row in <CompoundRow>[...addedRows, ...keptRows]) row.id: row,
    };
    if (!compoundIds.every(rowsById.containsKey)) {
      throw ArgumentError.value(
        compoundIds,
        'compoundIds',
        'A Protocol must reference active catalogue Compounds.',
      );
    }
    return <CompoundRow>[for (final id in compoundIds) rowsById[id]!];
  }

  /// The distinct [ProtocolOutcomeKind.metric] ids declared across [outcomes],
  /// in encounter order — the set [_requireActiveMetricRows] validates.
  List<String> _metricIdsOf(List<ProtocolTargetOutcomeDraft> outcomes) {
    return <String>[
      for (final outcome in outcomes)
        if (outcome.kind == ProtocolOutcomeKind.metric) outcome.metricId!,
    ];
  }

  /// Hard-rejects any [metricIds] that doesn't reference an active
  /// (non-archived) catalogue `Metric` — mirrors [_requireActiveCompoundRows].
  /// An empty list is a no-op (a Protocol with no `metric` outcomes never
  /// queries `Metrics` at all).
  Future<void> _requireActiveMetricRows(List<String> metricIds) async {
    if (metricIds.isEmpty) {
      return;
    }
    final rows = await (_database.select(_database.metrics)
          ..where((row) => row.deletedAt.isNull() & row.id.isIn(metricIds)))
        .get();
    final activeIds = rows.map((row) => row.id).toSet();
    if (!metricIds.every(activeIds.contains)) {
      throw ArgumentError.value(
        metricIds,
        'metricIds',
        'A Protocol target outcome must reference an active Metric.',
      );
    }
  }

  SimpleSelectStatement<$ProtocolsTable, ProtocolRow> _activeProtocolQuery({
    String? id,
  }) {
    final query = _database.select(_database.protocols)
      ..where((row) => row.deletedAt.isNull());
    if (id != null) {
      query.where((row) => row.id.equals(id));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.name),
      (row) => OrderingTerm.asc(row.id),
    ]);
    return query;
  }

  /// Member rows the plan reads: every row except those tombstoned by undo
  /// (`deleted_at` without `archived_on`), which never existed (D1), so
  /// archived members are included with their `archived_on`. Optionally
  /// scoped to one Protocol.
  SimpleSelectStatement<$ProtocolCompoundsTable, ProtocolCompoundRow>
      _plannedProtocolCompoundQuery({String? protocolId}) {
    return _database.select(_database.protocolCompounds)
      ..where((row) {
        Expression<bool> predicate =
            row.deletedAt.isNull() | row.archivedOn.isNotNull();
        if (protocolId != null) {
          predicate = predicate & row.protocolId.equals(protocolId);
        }
        return predicate;
      })
      ..orderBy([
        (row) => OrderingTerm.asc(row.position),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  SimpleSelectStatement<$ProtocolCompoundsTable, ProtocolCompoundRow>
      _activeProtocolCompoundQuery({String? protocolId}) {
    return _database.select(_database.protocolCompounds)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (protocolId != null) {
          predicate = predicate & row.protocolId.equals(protocolId);
        }
        return predicate;
      })
      ..orderBy([(row) => OrderingTerm.asc(row.position)]);
  }

  /// Schedule Version rows not tombstoned by undo, optionally scoped to one
  /// member (`ProtocolCompound`) row. A member has many: one per changed
  /// save, none ever edited.
  SimpleSelectStatement<$SchedulesTable, ScheduleRow> _activeScheduleQuery({
    String? protocolCompoundId,
    Set<String>? protocolCompoundIds,
  }) {
    final query = _database.select(_database.schedules)
      ..where((row) => row.deletedAt.isNull());
    if (protocolCompoundId != null) {
      query.where((row) => row.protocolCompoundId.equals(protocolCompoundId));
    } else if (protocolCompoundIds != null) {
      query.where((row) => row.protocolCompoundId.isIn(protocolCompoundIds));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.protocolCompoundId),
      (row) => OrderingTerm.asc(row.effectiveFrom),
      (row) => OrderingTerm.asc(row.id),
    ]);
    return query;
  }

  /// Active (non-archived) target-outcome rows, optionally scoped to one
  /// Protocol.
  SimpleSelectStatement<$ProtocolTargetOutcomesTable, ProtocolTargetOutcomeRow>
      _activeProtocolTargetOutcomeQuery({String? protocolId}) {
    return _database.select(_database.protocolTargetOutcomes)
      ..where((row) {
        var predicate = row.deletedAt.isNull();
        if (protocolId != null) {
          predicate = predicate & row.protocolId.equals(protocolId);
        }
        return predicate;
      })
      ..orderBy([(row) => OrderingTerm.asc(row.position)]);
  }

  List<ProtocolOptionRecord> _protocolOptionsFromRows(
    List<ProtocolRow> protocolRows,
  ) {
    return protocolRows.map(_protocolOptionFromRow).toList(growable: false);
  }

  ProtocolOptionRecord _protocolOptionFromRow(ProtocolRow row) {
    return ProtocolOptionRecord(
      id: row.id,
      name: row.name,
    );
  }

  List<ProtocolSummaryRecord> _protocolSummariesFromRows(
    List<ProtocolRow> protocolRows,
    List<ProtocolCompoundRow> memberRows,
  ) {
    final membersByProtocolId = <String, List<ProtocolCompoundRow>>{};
    for (final member in memberRows) {
      membersByProtocolId.putIfAbsent(member.protocolId, () => []).add(member);
    }

    return protocolRows.map((row) {
      final members = List<ProtocolCompoundRow>.of(
        membersByProtocolId[row.id] ?? const <ProtocolCompoundRow>[],
      )..sort((a, b) => a.position.compareTo(b.position));
      return ProtocolSummaryRecord(
        id: row.id,
        name: row.name,
        startLocalDate: ProtocolDayDate.parse(row.startLocalDate),
        endLocalDate: _nullableProtocolDay(row.endLocalDate),
        period: _protocolPeriodFromColumn(row.period),
        remindersEnabled: row.remindersEnabled,
        compoundIds: members.map((member) => member.compoundId).toList(
              growable: false,
            ),
      );
    }).toList(growable: false);
  }

  List<ProtocolEffectOptionRecord> _protocolEffectOptionsFromRows(
    List<ProtocolRow> protocolRows,
    List<ProtocolTargetOutcomeRow> targetOutcomeRows,
  ) {
    final targetOutcomesByProtocolId =
        <String, List<ProtocolTargetOutcomeRow>>{};
    for (final outcome in targetOutcomeRows) {
      targetOutcomesByProtocolId
          .putIfAbsent(outcome.protocolId, () => [])
          .add(outcome);
    }

    return protocolRows.map((row) {
      final targetOutcomes = List<ProtocolTargetOutcomeRow>.of(
        targetOutcomesByProtocolId[row.id] ??
            const <ProtocolTargetOutcomeRow>[],
      )..sort((a, b) => a.position.compareTo(b.position));
      return ProtocolEffectOptionRecord(
        id: row.id,
        name: row.name,
        targetOutcomes: targetOutcomes
            .map(_protocolTargetOutcomeRecordFromRow)
            .toList(growable: false),
      );
    }).toList(growable: false);
  }

  List<ProtocolRecord> _protocolsFromRows(
    List<ProtocolRow> protocolRows,
    List<ProtocolCompoundRow> memberRows,
    List<ScheduleRow> scheduleRows,
    List<ProtocolTargetOutcomeRow> targetOutcomeRows,
  ) {
    final membersByProtocolId = <String, List<ProtocolCompoundRow>>{};
    for (final member in memberRows) {
      membersByProtocolId.putIfAbsent(member.protocolId, () => []).add(member);
    }
    final versionsByProtocolCompoundId = <String, List<ScheduleRow>>{};
    for (final schedule in scheduleRows) {
      versionsByProtocolCompoundId
          .putIfAbsent(schedule.protocolCompoundId, () => [])
          .add(schedule);
    }
    final today = ProtocolDayDate.fromDateTime(DateTime.now());
    final targetOutcomesByProtocolId =
        <String, List<ProtocolTargetOutcomeRow>>{};
    for (final outcome in targetOutcomeRows) {
      targetOutcomesByProtocolId
          .putIfAbsent(outcome.protocolId, () => [])
          .add(outcome);
    }

    return protocolRows.map((row) {
      final members = List<ProtocolCompoundRow>.of(
        membersByProtocolId[row.id] ?? const <ProtocolCompoundRow>[],
      )..sort((a, b) => a.position.compareTo(b.position));
      final targetOutcomes = List<ProtocolTargetOutcomeRow>.of(
        targetOutcomesByProtocolId[row.id] ??
            const <ProtocolTargetOutcomeRow>[],
      )..sort((a, b) => a.position.compareTo(b.position));
      return ProtocolRecord(
        id: row.id,
        name: row.name,
        startLocalDate: ProtocolDayDate.parse(row.startLocalDate),
        endLocalDate: _nullableProtocolDay(row.endLocalDate),
        period: _protocolPeriodFromColumn(row.period),
        remindersEnabled: row.remindersEnabled,
        members: members.map(
          (member) {
            final versions = versionsByProtocolCompoundId[member.id] ??
                const <ScheduleRow>[];
            final current = _currentScheduleRow(versions);
            final inEffectToday = _scheduleRowInEffectOn(versions, today);
            return ProtocolMemberRecord(
              id: member.id,
              compoundId: member.compoundId,
              position: member.position,
              currentVersion:
                  current == null ? null : _scheduleRecordFromRow(current),
              versionInEffectToday: inEffectToday == null
                  ? null
                  : _scheduleRecordFromRow(inEffectToday),
            );
          },
        ).toList(growable: false),
        updatedAt: row.updatedAt,
        deletedAt: row.deletedAt,
        targetOutcomes: targetOutcomes
            .map(_protocolTargetOutcomeRecordFromRow)
            .toList(growable: false),
      );
    }).toList(growable: false);
  }

  /// Maps a persisted target-outcome row to its read model, REJECTING a kind
  /// stored outside the curated registry (same discipline as
  /// [_scheduleRecordFromRow]).
  ProtocolTargetOutcomeRecord _protocolTargetOutcomeRecordFromRow(
    ProtocolTargetOutcomeRow row,
  ) {
    return ProtocolTargetOutcomeRecord(
      id: row.id,
      kind: protocolOutcomeKindFromName(row.kind),
      metricId: row.metricId,
      position: row.position,
    );
  }

  /// Maps a persisted Schedule Version row to its read model, REJECTING a
  /// unit or route stored outside the curated registries (the same registry
  /// chokepoint discipline as `DoseRecord`) and a rule its codec rejects.
  ScheduleRecord _scheduleRecordFromRow(ScheduleRow row) {
    final unit = row.doseUnit;
    final route = row.route;
    return ScheduleRecord(
      id: row.id,
      protocolCompoundId: row.protocolCompoundId,
      effectiveFrom: ProtocolDayDate.parse(row.effectiveFrom),
      rule: ScheduleRule.fromJson(jsonDecode(row.rule)),
      doseAmountValue: row.doseAmountValue,
      doseAmountEntered: row.doseAmountEntered,
      doseUnit: unit == null ? null : doseUnitFromName(unit),
      route: route == null ? null : doseRouteFromName(route),
      updatedAt: row.updatedAt,
    );
  }

  bool _sameCompoundOptionRecords(
    List<CompoundOptionRecord> left,
    List<CompoundOptionRecord> right,
  ) {
    return _sameListBy(left, right, _sameCompoundOptionRecord);
  }

  bool _sameCompoundOptionRecord(
    CompoundOptionRecord left,
    CompoundOptionRecord right,
  ) {
    return left.id == right.id && left.name == right.name;
  }

  bool _sameCompoundScheduleOptionRecords(
    List<CompoundScheduleOptionRecord> left,
    List<CompoundScheduleOptionRecord> right,
  ) {
    return _sameListBy(left, right, _sameCompoundScheduleOptionRecord);
  }

  bool _sameCompoundScheduleOptionRecord(
    CompoundScheduleOptionRecord left,
    CompoundScheduleOptionRecord right,
  ) {
    return left.id == right.id &&
        left.name == right.name &&
        left.defaultUnit == right.defaultUnit &&
        left.defaultRoute == right.defaultRoute &&
        left.isArchived == right.isArchived &&
        _sameListBy(left.purposeIds, right.purposeIds, (a, b) => a == b);
  }

  bool _sameProtocolOptionRecords(
    List<ProtocolOptionRecord> left,
    List<ProtocolOptionRecord> right,
  ) {
    return _sameListBy(left, right, _sameProtocolOptionRecord);
  }

  bool _sameProtocolOptionRecord(
    ProtocolOptionRecord left,
    ProtocolOptionRecord right,
  ) {
    return left.id == right.id && left.name == right.name;
  }

  bool _sameProtocolSummaryRecords(
    List<ProtocolSummaryRecord> left,
    List<ProtocolSummaryRecord> right,
  ) {
    return _sameListBy(left, right, _sameProtocolSummaryRecord);
  }

  bool _sameProtocolSummaryRecord(
    ProtocolSummaryRecord left,
    ProtocolSummaryRecord right,
  ) {
    return left.id == right.id &&
        left.name == right.name &&
        left.startLocalDate == right.startLocalDate &&
        left.endLocalDate == right.endLocalDate &&
        _samePeriod(left.period, right.period) &&
        left.remindersEnabled == right.remindersEnabled &&
        _sameRowList(left.compoundIds, right.compoundIds);
  }

  bool _sameProtocolEffectOptionRecords(
    List<ProtocolEffectOptionRecord> left,
    List<ProtocolEffectOptionRecord> right,
  ) {
    return _sameListBy(left, right, _sameProtocolEffectOptionRecord);
  }

  bool _sameProtocolEffectOptionRecord(
    ProtocolEffectOptionRecord left,
    ProtocolEffectOptionRecord right,
  ) {
    return left.id == right.id &&
        left.name == right.name &&
        _sameProtocolTargetOutcomeRecords(
          left.targetOutcomes,
          right.targetOutcomes,
        );
  }

  bool _sameProtocolRecord(ProtocolRecord? left, ProtocolRecord? right) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return left.id == right.id &&
        left.name == right.name &&
        left.startLocalDate == right.startLocalDate &&
        left.endLocalDate == right.endLocalDate &&
        _samePeriod(left.period, right.period) &&
        left.remindersEnabled == right.remindersEnabled &&
        left.updatedAt == right.updatedAt &&
        left.deletedAt == right.deletedAt &&
        _sameProtocolMemberRecords(left.members, right.members) &&
        _sameProtocolTargetOutcomeRecords(
          left.targetOutcomes,
          right.targetOutcomes,
        );
  }

  bool _sameProtocolMemberRecords(
    List<ProtocolMemberRecord> left,
    List<ProtocolMemberRecord> right,
  ) {
    return _sameListBy(left, right, _sameProtocolMemberRecord);
  }

  bool _sameProtocolMemberRecord(
    ProtocolMemberRecord left,
    ProtocolMemberRecord right,
  ) {
    return left.id == right.id &&
        left.compoundId == right.compoundId &&
        left.position == right.position &&
        _sameScheduleRecord(left.currentVersion, right.currentVersion) &&
        _sameScheduleRecord(
          left.versionInEffectToday,
          right.versionInEffectToday,
        );
  }

  bool _samePeriod(ProtocolPeriod? left, ProtocolPeriod? right) {
    if (left == null || right == null) {
      return left == right;
    }
    return jsonEncode(left.toJson()) == jsonEncode(right.toJson());
  }

  bool _sameScheduleRecord(ScheduleRecord? left, ScheduleRecord? right) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return left.id == right.id &&
        left.protocolCompoundId == right.protocolCompoundId &&
        left.effectiveFrom == right.effectiveFrom &&
        jsonEncode(left.rule.toJson()) == jsonEncode(right.rule.toJson()) &&
        left.doseAmountValue == right.doseAmountValue &&
        left.doseAmountEntered == right.doseAmountEntered &&
        left.doseUnit == right.doseUnit &&
        left.route == right.route &&
        left.updatedAt == right.updatedAt;
  }

  bool _sameProtocolTargetOutcomeRecords(
    List<ProtocolTargetOutcomeRecord> left,
    List<ProtocolTargetOutcomeRecord> right,
  ) {
    return _sameListBy(left, right, _sameProtocolTargetOutcomeRecord);
  }

  bool _sameProtocolTargetOutcomeRecord(
    ProtocolTargetOutcomeRecord left,
    ProtocolTargetOutcomeRecord right,
  ) {
    return left.id == right.id &&
        left.kind == right.kind &&
        left.metricId == right.metricId &&
        left.position == right.position;
  }

  Future<ProtocolRow> _requireProtocolRow(String id) async {
    final row = await (_database.select(_database.protocols)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Protocol not found: $id.');
    }
    return row;
  }

  Future<ProtocolCompoundRow> _requireProtocolCompoundRow(String id) async {
    final row = await (_database.select(_database.protocolCompounds)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Protocol member not found: $id.');
    }
    return row;
  }

  Future<ScheduleRow> _requireScheduleRow(String id) async {
    final row = await (_database.select(_database.schedules)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Schedule not found: $id.');
    }
    return row;
  }

  Future<ProtocolTargetOutcomeRow> _requireProtocolTargetOutcomeRow(
    String id,
  ) async {
    final row = await (_database.select(_database.protocolTargetOutcomes)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Protocol target outcome not found: $id.');
    }
    return row;
  }
}

/// The day's log order for Doses on one Protocol Day: the Dose's clock where
/// it was taken ([DoseRecord.clock]), date and time to the minute, then id.
/// The day's log and the Consistency view's day list sort by it, so the rows
/// read in clock order.
///
/// The clock's date leads. That is matching's order (D6 step 2: local time,
/// then id) whenever every clock falls on the Protocol Day, so the rows then
/// take one day's Doses in the order matching numbers them. A Dose whose
/// clock falls on another date (a draft that named its own local date, or a
/// Dose with no offset read in a device zone it wasn't logged in) stays in
/// clock order instead of being placed by its time of day alone, and there
/// the two orders can differ; matching is left as D6 defines it. Sorting by
/// time of day alone would list such a Dose out of clock order (08:00 the
/// next morning before 17:00 the day before).
int _compareDosesByClock(DoseRecord a, DoseRecord b) {
  final byClock = _clockToTheMinute(a).compareTo(_clockToTheMinute(b));
  return byClock != 0 ? byClock : a.id.compareTo(b.id);
}

DateTime _clockToTheMinute(DoseRecord dose) {
  final clock = dose.clock;
  return DateTime.utc(
    clock.year,
    clock.month,
    clock.day,
    clock.hour,
    clock.minute,
  );
}

/// Which entity an `Effect` window is anchored to (PROTOCOLS.md §1.4, §4,
///): a `Protocol` course, or a single `Compound`'s own logged Dose
/// timeline (ad hoc — no Protocol required). Exactly one of
/// [protocolId]/[compoundId] is set.
class EffectWindowSource {
  const EffectWindowSource.protocol(this.protocolId) : compoundId = null;

  const EffectWindowSource.compound(this.compoundId) : protocolId = null;

  final String? protocolId;
  final String? compoundId;

  bool get isProtocol => protocolId != null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EffectWindowSource &&
            runtimeType == other.runtimeType &&
            protocolId == other.protocolId &&
            compoundId == other.compoundId;
  }

  @override
  int get hashCode => Object.hash(protocolId, compoundId);
}

/// Assembles the `Effect` view's window + outcome deltas (PROTOCOLS.md §4,
///) — the foundation of the Protocols payoff screen. Every read here
/// is a fresh computation off the existing stores: it never writes anything,
/// and the delta computation itself (`computeOutcomeEffect`) is a pure
/// function it merely feeds ("join, never merge", §2). No new table, no new
/// sync entity — this composes [ProtocolsRepository] (the actual logged Dose
/// timeline) and [MetricRepository] (outcome Readings) plus a direct,
/// read-only Workout volume query for the `performance` outcome kind.
class EffectRepository {
  const EffectRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  /// The `Effect` window for a `Protocol`: DURING is the Protocol's own
  /// declared start/end — never the Schedule/plan, but a Protocol's start/end
  /// ARE plan dates by definition, which is why a Compound-only window
  /// ([windowForCompound]) instead derives DURING from the actual logged
  /// Doses.
  ///
  /// The bounds are local dates, so they become instants through
  /// [effectBoundsFromLocalDates] at the device's current UTC offset: local
  /// midnight of the start, and local midnight of the day after the
  /// inclusive end. The Effect math itself is unchanged.
  EffectWindow windowForProtocol(ProtocolRecord protocol, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final bounds = effectBoundsFromLocalDates(
      startLocalDate: protocol.startLocalDate,
      endLocalDate: protocol.endLocalDate,
      timezoneOffsetMinutes: at.toLocal().timeZoneOffset.inMinutes,
    );
    return effectWindowForProtocol(
      startDate: bounds.startDate,
      endDate: bounds.endDate,
      now: at,
    );
  }

  /// The `Effect` window for a single `Compound`, ad hoc (no `Protocol`
  /// required, PROTOCOLS.md §1.4): DURING is derived from the bounds of the
  /// Compound's ACTUAL logged `Dose`s (earliest to latest), never a plan —
  /// there is no Schedule to fall back to at this level anyway. Returns
  /// `null` when the Compound has no logged Dose (no window can be derived).
  Future<EffectWindow?> windowForCompound(
    String compoundId, {
    DateTime? now,
  }) async {
    final doses = await _repositories.protocols.dosesForCompound(compoundId);
    return effectWindowForDoseTimes(
      doses.map((dose) => dose.tookAt),
      now: now ?? DateTime.now(),
    );
  }

  /// The outcome samples for [outcome] over [window]'s full before-through-
  /// after span — the raw input to `computeOutcomeEffect`. A `metric`
  /// outcome reads the existing `Metric` Readings; a `performance`
  /// outcome reads [performanceVolumeSamples]. Never fabricates a sample: a
  /// Reading missing a scalar value/instant is simply excluded, not zeroed.
  ///
  /// A Lab Metric (a Metric with a `labTestKey`) reads through
  /// [_labMetricSamples] instead: the Lab Results of every Metric with its
  /// key, collapsed before windowing (docs/designs/lab-results.md, Result
  /// identity and the collapse).
  Future<List<EffectSample>> samplesFor(
    EffectOutcomeSelection outcome,
    EffectWindow window,
  ) async {
    switch (outcome.kind) {
      case ProtocolOutcomeKind.metric:
        final metricId = outcome.metricId;
        if (metricId == null) {
          return const <EffectSample>[];
        }
        // Read whatever the Metric's own `deletedAt`: an archived Lab Metric
        // (left by undoing the save that created it) still names its Lab
        // Test. Only a Lab Metric takes this branch; any other Metric keeps
        // [MetricRepository.metricSeries], which ignores an archived Metric.
        final labTestKey = await (_database.selectOnly(_database.metrics)
              ..addColumns([_database.metrics.labTestKey])
              ..where(_database.metrics.id.equals(metricId)))
            .map((row) => row.read(_database.metrics.labTestKey))
            .getSingleOrNull();
        if (labTestKey != null) {
          return _labMetricSamples(labTestKey, window);
        }
        final series = await _repositories.metrics.metricSeries(
          metricId,
          from: window.beforeStart,
          to: window.afterEnd,
        );
        if (series == null) {
          return const <EffectSample>[];
        }
        return series.readings
            .where(
              (reading) =>
                  reading.atTime != null && reading.scalarValue != null,
            )
            .map(
              (reading) => EffectSample(
                at: reading.atTime!,
                value: reading.scalarValue!,
              ),
            )
            .toList(growable: false);
      case ProtocolOutcomeKind.performance:
        return performanceVolumeSamples(
          from: window.beforeStart,
          to: window.afterEnd,
        );
    }
  }

  /// The Effect samples of the Lab Test [labTestKey] over [window].
  ///
  /// Reads the live readings of **every** Metric with the key, ignoring each
  /// Lab Metric's own `deletedAt` (identity is per Lab Test, not per Metric
  /// row), and applies [collapseLabResults] to the **whole** key series
  /// before keeping the readings inside the window. The order matters: an
  /// interim and its final share `lab.collected` but each is anchored at its
  /// own instant (a final entered at another UTC offset, say), so a final
  /// outside the window must still hide its interim inside it. Windowing
  /// first would let the superseded interim through as a sample.
  ///
  /// The window bounds and the order (oldest first, then by id) are the ones
  /// [MetricRepository.metricSeries] uses for any other Metric. A reading
  /// with no instant or no scalar value (a Limit Result such as `< 1`) is
  /// skipped, never zeroed.
  Future<List<EffectSample>> _labMetricSamples(
    String labTestKey,
    EffectWindow window,
  ) async {
    final from = window.beforeStart;
    final to = window.afterEnd;
    final kept = (await _repositories.labResults
            ._collapsedKeyReadingRows(labTestKey))
        .map(_metricReadingRecordFromRow)
        .where((reading) {
      final startsInTime =
          (reading.atTime != null && !reading.atTime!.isBefore(from)) ||
              (reading.windowEndedAt != null &&
                  !reading.windowEndedAt!.isBefore(from));
      final endsInTime =
          (reading.atTime != null && reading.atTime!.isBefore(to)) ||
              (reading.windowStartedAt != null &&
                  reading.windowStartedAt!.isBefore(to));
      return startsInTime && endsInTime;
    }).toList()
      ..sort((a, b) {
        final byAt = _compareNullableInstants(a.atTime, b.atTime);
        if (byAt != 0) return byAt;
        final byWindowEnd =
            _compareNullableInstants(a.windowEndedAt, b.windowEndedAt);
        if (byWindowEnd != 0) return byWindowEnd;
        return a.id.compareTo(b.id);
      });
    return kept
        .where(
          (reading) => reading.atTime != null && reading.scalarValue != null,
        )
        .map(
          (reading) => EffectSample(
            at: reading.atTime!,
            value: reading.scalarValue!,
          ),
        )
        .toList(growable: false);
  }

  /// SQLite's ascending order for nullable instants: null first.
  static int _compareNullableInstants(DateTime? a, DateTime? b) {
    if (a == null) return b == null ? 0 : -1;
    if (b == null) return 1;
    return a.compareTo(b);
  }

  /// The ACTUAL logged `Dose` markers for the `Effect` view's dose-overlay
  /// timeline (PROTOCOLS.md §4): the real (tz-frozen) `Dose.tookAt`
  /// times for [source], scoped to [window]'s full before-through-after span
  /// — the same span [samplesFor] reads outcomes over, so the outcome series
  /// and the dose markers always share one time axis. Oldest first. NEVER
  /// reads the Schedule/plan (§1.4): a Protocol source reads Doses TAGGED to
  /// it, and a Compound source reads its own logged Dose timeline
  /// ([dosesForCompound]) — either way, this is a pure read that stores
  /// nothing.
  Future<List<DoseRecord>> doseMarkersFor(
    EffectWindowSource source,
    EffectWindow window,
  ) async {
    final doses = source.isProtocol
        ? await _repositories.protocols.dosesForProtocol(source.protocolId!)
        : await _repositories.protocols.dosesForCompound(source.compoundId!);
    return doses
        .where(
          (dose) =>
              !dose.tookAt.isBefore(window.beforeStart) &&
              dose.tookAt.isBefore(window.afterEnd),
        )
        .toList(growable: false);
  }

  /// The before/during/after delta for ONE outcome over [window] — the
  /// composed read + the pure `computeOutcomeEffect` in one call.
  Future<OutcomeEffectResult> computeOutcome({
    required EffectWindow window,
    required EffectOutcomeSelection outcome,
  }) async {
    final samples = await samplesFor(outcome, window);
    return computeOutcomeEffect(window: window, samples: samples);
  }

  /// The dose-response table for ONE outcome over [window] (PROTOCOLS.md
  /// §4): the composed read (the ACTUAL logged `Dose` markers via
  /// [doseMarkersFor] — NEVER the Schedule/plan — plus the outcome's
  /// samples via [samplesFor]) + the pure `computeDoseResponseTable` in one
  /// call. Mirrors [computeOutcome]'s shape; a read-only composition that
  /// stores nothing.
  Future<List<DoseResponseRow>> doseResponseFor({
    required EffectWindowSource source,
    required EffectWindow window,
    required EffectOutcomeSelection outcome,
  }) async {
    final doses = await doseMarkersFor(source, window);
    final samples = await samplesFor(outcome, window);
    return computeDoseResponseTable(doses: doses, samples: samples);
  }

  /// A read-only performance proxy (PROTOCOLS.md §4: "performance comes from
  /// Workout analytics") for the `Effect` view: one [EffectSample] per
  /// Workout session in `[from, to)` whose `at` is the session's start and
  /// whose value is the session's total logged volume in kilograms
  /// ([sessionLoadVolumeKilograms] over its completed sets, so kg and lb add
  /// up and assisted-load exercises are excluded). A session with no such
  /// set is EXCLUDED (not fabricated as a zero) — e.g. an
  /// endurance/duration-only session contributes no volume sample.
  Future<List<EffectSample>> performanceVolumeSamples({
    required DateTime from,
    required DateTime to,
  }) async {
    final sessionRows = await (_database.select(_database.workoutSessions)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.startedAt.isBiggerOrEqualValue(from) &
                row.startedAt.isSmallerThanValue(to),
          ))
        .get();
    if (sessionRows.isEmpty) {
      return const <EffectSample>[];
    }

    final sessionIds = sessionRows.map((row) => row.id).toList();
    final setRows = await (_database.select(_database.loggedSets)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.isCompleted.equals(true) &
                row.workoutId.isIn(sessionIds) &
                row.loadValue.isNotNull() &
                row.repsValue.isNotNull(),
          ))
        .get();

    // Archived exercises still count: archive keeps history.
    final exerciseIds = setRows.map((row) => row.exerciseId).toSet();
    final loadModeByExerciseId = <String, ExerciseLoadMode>{
      for (final exercise in await (_database.select(_database.exercises)
            ..where((row) => row.id.isIn(exerciseIds)))
          .get())
        exercise.id: ExerciseLoadMode.values.byName(exercise.loadMode),
    };
    final setsBySessionId = <String, List<SessionVolumeSet>>{};
    for (final row in setRows) {
      setsBySessionId
          .putIfAbsent(row.workoutId, () => <SessionVolumeSet>[])
          .add(
            SessionVolumeSet(
              loadMode: loadModeByExerciseId[row.exerciseId] ??
                  ExerciseLoadMode.added,
              values: _loggedSetValuesFromRow(row),
            ),
          );
    }

    final samples = <EffectSample>[];
    for (final session in sessionRows) {
      final sessionSets = setsBySessionId[session.id];
      final volume =
          sessionSets == null ? null : sessionLoadVolumeKilograms(sessionSets);
      if (volume == null) {
        continue;
      }
      samples.add(EffectSample(at: session.startedAt, value: volume));
    }
    return samples;
  }
}

/// A chosen outcome to correlate in the `Effect` view (PROTOCOLS.md §1.4, §4,
///): either one specific catalogue `Metric`, or `performance`
/// (Workout analytics broadly — no `Metric` row backs it). Mirrors
/// [ProtocolTargetOutcomeDraft]/[ProtocolTargetOutcomeRecord]'s shape so a
/// Protocol's declared target outcomes seed this 1:1, but a value here is
/// never persisted — the `Effect` view's outcome selection is always ad hoc
/// and in-memory (PROTOCOLS.md §4: "can be adjusted ad hoc").
class EffectOutcomeSelection {
  const EffectOutcomeSelection.metric(this.metricId)
      : kind = ProtocolOutcomeKind.metric;

  const EffectOutcomeSelection.performance()
      : kind = ProtocolOutcomeKind.performance,
        metricId = null;

  /// Seeds one selection from a Protocol's declared target outcome
  /// — the same kind/metricId, just detached from the Protocol so
  /// it can be adjusted ad hoc without touching the plan.
  factory EffectOutcomeSelection.fromTargetOutcome(
    ProtocolTargetOutcomeRecord outcome,
  ) {
    return outcome.kind == ProtocolOutcomeKind.metric
        ? EffectOutcomeSelection.metric(outcome.metricId!)
        : const EffectOutcomeSelection.performance();
  }

  final ProtocolOutcomeKind kind;
  final String? metricId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EffectOutcomeSelection &&
            runtimeType == other.runtimeType &&
            kind == other.kind &&
            metricId == other.metricId;
  }

  @override
  int get hashCode => Object.hash(kind, metricId);
}

class WorkoutExerciseRepository {
  const WorkoutExerciseRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> create(
    WorkoutExerciseDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _create(draft, context));
  }

  Future<WorkoutExerciseRecord?> getById(String id) async {
    final row = await (_database.select(_database.workoutExercises)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _workoutExerciseFromRow(row);
  }

  Future<List<WorkoutExerciseRecord>> listActiveForWorkout(
    String workoutId,
  ) async {
    final rows = await _activeWorkoutExerciseQuery(workoutId: workoutId).get();
    return rows.map(_workoutExerciseFromRow).toList(growable: false);
  }

  Future<List<WorkoutExerciseRecord>> listActiveForWorkoutIds(
    Set<String> workoutIds,
  ) async {
    if (workoutIds.isEmpty) {
      return const <WorkoutExerciseRecord>[];
    }

    final rows =
        await _activeWorkoutExerciseQuery(workoutIds: workoutIds).get();
    return rows.map(_workoutExerciseFromRow).toList(growable: false);
  }

  Future<List<WorkoutExerciseRecord>> listAllActive() async {
    final rows = await _activeWorkoutExerciseQuery().get();
    return rows.map(_workoutExerciseFromRow).toList(growable: false);
  }

  Future<void> softDelete(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.deletedAt != null) {
        return;
      }

      await _softDeleteAffectedExerciseGroupMemberships(before, context);
      await _repositories.workoutSessions._softDeleteWorkoutExercise(
        before,
        context,
      );

      final sets = await (_repositories.sets
              ._activeLoggedSetQuery(workoutId: before.workoutId)
            ..where((row) => row.exerciseId.equals(before.exerciseId)))
          .get();
      for (final set in sets) {
        await _repositories.workoutSessions._softDeleteLoggedSet(set, context);
      }
    });
  }

  Future<void> reorderForWorkout({
    required String workoutId,
    required List<String> orderedIds,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final activeRows =
          await _activeWorkoutExerciseQuery(workoutId: workoutId).get();
      final rowById = <String, WorkoutExerciseRow>{
        for (final row in activeRows) row.id: row,
      };
      final uniqueOrderedIds = orderedIds.toSet();
      if (uniqueOrderedIds.length != orderedIds.length ||
          uniqueOrderedIds.length != rowById.length ||
          !rowById.keys.toSet().containsAll(orderedIds)) {
        throw ArgumentError.value(
          orderedIds,
          'orderedIds',
          'Reorder ids must include each active workout exercise exactly once.',
        );
      }

      await _writePositions(
        [for (final id in orderedIds) rowById[id]!],
        [for (var index = 0; index < orderedIds.length; index += 1) index],
        context,
      );

      await _repositories.exerciseGroups._reconcileAfterWorkoutExerciseReorder(
        workoutId: workoutId,
        orderedWorkoutExerciseIds: orderedIds,
        context: context,
      );
    });
  }

  /// Replaces the remaining plan of [workoutExerciseId] with the Exercise
  /// [newExerciseId], and returns the new Workout Exercise's id.
  ///
  /// The new Workout Exercise takes the old one's place in the Workout order
  /// and in its Exercise Group, and gets one Planned Set for each of the old
  /// one's Planned Sets, in plan order (same `position` and
  /// `plannedRestAfter`). Their values are [plannedValuesFor] over one block
  /// with no targets, paired by Set Ordinal with the new Exercise's Last
  /// Session ([LoggedSetRepository.rememberSetsForWorkout]): load absent and
  /// `"0"` elsewhere when it has none (docs/designs/exercise-memory.md,
  /// Technical Plan section 3). The
  /// old one keeps its Performed Sets: when it has any, it moves directly
  /// after its group's last member (grouped) or after the new one
  /// (ungrouped), outside the group; otherwise it is soft-deleted.
  ///
  /// Throws [AlreadyInWorkoutException] when [newExerciseId] is already
  /// active in the Workout. That check comes first because `_create` quietly
  /// returns the existing row, which would merge two exercises' plans.
  ///
  /// Writes every row at most once under [batchId], in one transaction, so
  /// `undoBatch(batchId)` reverses the whole Replace without conflicts. That
  /// is why it does not call [create], [reorderForWorkout] or
  /// `exerciseGroups.update`: each writes its own entries, and the reorder's
  /// group reconciliation rewrites rows the reorder just wrote. Every group's
  /// members stay adjacent in the final order, so a later reorder's
  /// reconciliation keeps the group whole.
  Future<String> replace(
    String workoutExerciseId,
    String newExerciseId, {
    required String batchId,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final old = await _requireRow(workoutExerciseId);
      if (old.deletedAt != null) {
        throw StateError('Workout exercise is deleted: $workoutExerciseId.');
      }
      final workoutId = old.workoutId;
      final activeRows =
          await _activeWorkoutExerciseQuery(workoutId: workoutId).get();
      if (activeRows.any((row) => row.exerciseId == newExerciseId)) {
        throw AlreadyInWorkoutException(
          workoutId: workoutId,
          exerciseId: newExerciseId,
        );
      }
      // An archived Exercise is refused too: the picker offers only active
      // ones, so it was archived (here or by a sync) after the pick.
      final newExercise = await _repositories.exercises.getById(newExerciseId);
      if (newExercise == null) {
        throw StateError('Exercise not found: $newExerciseId.');
      }
      if (newExercise.deletedAt != null) {
        throw StateError('Exercise is archived: $newExerciseId.');
      }

      // `_activeLoggedSetQuery` ignores `exerciseId` alongside `workoutId`,
      // so the exercise is filtered here, as [softDelete] does.
      final oldSets =
          await (_repositories.sets._activeLoggedSetQuery(workoutId: workoutId)
                ..where((row) => row.exerciseId.equals(old.exerciseId)))
              .get();
      final plannedSets =
          oldSets.where((set) => !set.isCompleted).toList(growable: false);
      final oldKeepsPerformedSet = oldSets.any((set) => set.isCompleted);

      final membership = await (_database.select(
        _database.exerciseGroupMembers,
      )
            ..where(
              (row) =>
                  row.deletedAt.isNull() & row.workoutExerciseId.equals(old.id),
            )
            ..orderBy([(row) => OrderingTerm.asc(row.position)])
            ..limit(1))
          .getSingleOrNull();
      final groupMemberIds = membership == null
          ? const <String>{}
          : (await _repositories.exerciseGroups
                  ._activeExerciseGroupMemberQuery(
                    groupId: membership.groupId,
                  )
                  .get())
              .map((row) => row.workoutExerciseId)
              .toSet();

      // 1. The final order, with the new Workout Exercise as a null slot.
      final order = <String?>[
        for (final row in activeRows) row.id == old.id ? null : row.id,
      ];
      final newIndex = activeRows.indexWhere((row) => row.id == old.id);
      if (oldKeepsPerformedSet) {
        // After the new one, or after the group's last member (old's own
        // slot is null, so it never matches).
        final lastMember = order.lastIndexWhere(groupMemberIds.contains);
        order.insert(math.max(newIndex, lastMember) + 1, old.id);
      }

      // 2. Insert the new one at its place; write each other row whose
      // position changes, once (`old` included when it moves). No group
      // reconciliation: see above.
      final rowById = <String, WorkoutExerciseRow>{
        for (final row in activeRows) row.id: row,
      };
      final newId = await _insertAt(
        workoutId: workoutId,
        exerciseId: newExerciseId,
        position: newIndex,
        context: context,
      );
      final movedRows = <WorkoutExerciseRow>[];
      final movedPositions = <int>[];
      for (var index = 0; index < order.length; index += 1) {
        final id = order[index];
        if (id != null) {
          movedRows.add(rowById[id]!);
          movedPositions.add(index);
        }
      }
      await _writePositions(movedRows, movedPositions, context);

      // 3. The member row points at the new one: same group, same position.
      if (membership != null) {
        await (_database.update(_database.exerciseGroupMembers)
              ..where((table) => table.id.equals(membership.id)))
            .write(
          ExerciseGroupMembersCompanion(
            workoutExerciseId: Value<String>(newId),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after =
            await _repositories.exerciseGroups._requireMemberRow(membership.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.exerciseGroupMembersTable,
          entityId: membership.id,
          beforeImage: _exerciseGroupMemberImage(membership),
          afterImage: _exerciseGroupMemberImage(after),
        );
      }

      // 4. Each Planned Set moves to the new Exercise: tombstoned and
      // recreated, since a Set's values belong to its own Exercise Type.
      if (plannedSets.isNotEmpty) {
        final memory = (await _repositories.sets.rememberSetsForWorkout(
              workoutId,
              <String>[newExerciseId],
            ))[newExerciseId] ??
            RememberedSets.none;
        final planned = plannedValuesFor(
          blocks: <PlannedBlock>[
            PlannedBlock(
              targets: null,
              repeat: plannedSets.length,
              restAfter: null,
            ),
          ],
          dimensions: newExercise.type.dimensions,
          memory: memory,
        );
        for (var index = 0; index < plannedSets.length; index += 1) {
          final moved = plannedSets[index];
          await _repositories.workoutSessions._softDeleteLoggedSet(
            moved,
            context,
          );
          await _repositories.sets._create(
            LoggedSetDraft(
              workoutId: workoutId,
              exerciseId: newExerciseId,
              position: moved.position,
              values: planned[index].values,
              plannedRestAfter: moved.plannedRestAfter == null
                  ? null
                  : Duration(seconds: moved.plannedRestAfter!),
            ),
            context,
          );
        }
      }

      // 5. With nothing performed, `old` leaves the Workout. Its Sets were
      // handled in step 4 and its membership moved in step 3.
      if (!oldKeepsPerformedSet) {
        await _repositories.workoutSessions._softDeleteWorkoutExercise(
          old,
          context,
        );
      }

      return newId;
    });
  }

  Stream<List<WorkoutExerciseRecord>> watchAllActive() {
    return _activeWorkoutExerciseQuery().watch().map(
          (rows) => rows.map(_workoutExerciseFromRow).toList(growable: false),
        );
  }

  Stream<List<WorkoutExerciseRecord>> watchActiveForWorkout(String workoutId) {
    return _activeWorkoutExerciseQuery(workoutId: workoutId).watch().map(
          (rows) => rows.map(_workoutExerciseFromRow).toList(growable: false),
        );
  }

  Stream<List<WorkoutExerciseRecord>> watchActiveForWorkoutIds(
    Set<String> workoutIds,
  ) {
    if (workoutIds.isEmpty) {
      return Stream<List<WorkoutExerciseRecord>>.value(
        const <WorkoutExerciseRecord>[],
      );
    }

    return _activeWorkoutExerciseQuery(workoutIds: workoutIds).watch().map(
          (rows) => rows.map(_workoutExerciseFromRow).toList(growable: false),
        );
  }

  SimpleSelectStatement<$WorkoutExercisesTable, WorkoutExerciseRow>
      _activeWorkoutExerciseQuery({
    String? workoutId,
    Set<String>? workoutIds,
  }) {
    final query = _database.select(_database.workoutExercises)
      ..where((row) => row.deletedAt.isNull());
    if (workoutId != null) {
      query.where((row) => row.workoutId.equals(workoutId));
    } else if (workoutIds != null) {
      query.where((row) => row.workoutId.isIn(workoutIds));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.workoutId),
      (row) => OrderingTerm.asc(row.position),
    ]);
    return query;
  }

  Future<String> _create(
    WorkoutExerciseDraft draft,
    WriteContext context,
  ) async {
    final existing = await (_database.select(_database.workoutExercises)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.workoutId.equals(draft.workoutId) &
                row.exerciseId.equals(draft.exerciseId),
          )
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) {
      return existing.id;
    }

    final activeRows =
        await _activeWorkoutExerciseQuery(workoutId: draft.workoutId).get();
    return _insertAt(
      workoutId: draft.workoutId,
      exerciseId: draft.exerciseId,
      position: _nextPosition(activeRows, (row) => row.position),
      context: context,
    );
  }

  /// Inserts a Workout Exercise at [position] and logs it, writing no other
  /// row. [_create] appends through it; [replace] calls it directly because
  /// it must neither return an existing row nor append at the end.
  Future<String> _insertAt({
    required String workoutId,
    required String exerciseId,
    required int position,
    required WriteContext context,
  }) async {
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.workoutExercises).insert(
          WorkoutExercisesCompanion.insert(
            id: id,
            workoutId: workoutId,
            exerciseId: exerciseId,
            position: position,
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.workoutExercisesTable,
      entityId: id,
      beforeImage: null,
      afterImage: _workoutExerciseImage(after),
    );

    return id;
  }

  /// Writes each of [rows] whose stored position differs from its entry in
  /// [positions], once, and logs it; for [reorderForWorkout] and [replace].
  Future<void> _writePositions(
    List<WorkoutExerciseRow> rows,
    List<int> positions,
    WriteContext context,
  ) async {
    for (var index = 0; index < rows.length; index += 1) {
      final row = rows[index];
      final position = positions[index];
      if (row.position == position) {
        continue;
      }

      await (_database.update(_database.workoutExercises)
            ..where((table) => table.id.equals(row.id)))
          .write(
        WorkoutExercisesCompanion(
          position: Value<int>(position),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(row.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.workoutExercisesTable,
        entityId: row.id,
        beforeImage: _workoutExerciseImage(row),
        afterImage: _workoutExerciseImage(after),
      );
    }
  }

  Future<void> _softDeleteAffectedExerciseGroupMemberships(
    WorkoutExerciseRow workoutExercise,
    WriteContext context,
  ) async {
    final memberships = await (_database.select(_database.exerciseGroupMembers)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.workoutExerciseId.equals(workoutExercise.id),
          ))
        .get();
    if (memberships.isEmpty) {
      return;
    }

    for (final membership in memberships) {
      final group = await (_database.select(_database.exerciseGroups)
            ..where(
              (row) =>
                  row.id.equals(membership.groupId) &
                  row.deletedAt.isNull() &
                  row.workoutId.equals(workoutExercise.workoutId),
            ))
          .getSingleOrNull();
      if (group == null) {
        continue;
      }

      final activeMembers = await _repositories.exerciseGroups
          ._activeExerciseGroupMemberQuery(groupId: group.id)
          .get();
      final remainingMembers = activeMembers
          .where((row) => row.workoutExerciseId != workoutExercise.id)
          .toList(growable: false);

      await _repositories.workoutSessions._softDeleteExerciseGroupMember(
        membership,
        context,
      );
      if (remainingMembers.length < 2) {
        for (final member in remainingMembers) {
          await _repositories.workoutSessions._softDeleteExerciseGroupMember(
            member,
            context,
          );
        }
        await _repositories.workoutSessions._softDeleteExerciseGroup(
          group,
          context,
        );
      } else {
        await _writeExerciseGroupMemberPositions(remainingMembers, context);
      }
    }
  }

  Future<void> _writeExerciseGroupMemberPositions(
    List<ExerciseGroupMemberRow> members,
    WriteContext context,
  ) async {
    for (var index = 0; index < members.length; index += 1) {
      final member = members[index];
      if (member.position == index) {
        continue;
      }

      await (_database.update(_database.exerciseGroupMembers)
            ..where((row) => row.id.equals(member.id)))
          .write(
        ExerciseGroupMembersCompanion(
          position: Value<int>(index),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after =
          await _repositories.exerciseGroups._requireMemberRow(member.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseGroupMembersTable,
        entityId: member.id,
        beforeImage: _exerciseGroupMemberImage(member),
        afterImage: _exerciseGroupMemberImage(after),
      );
    }
  }

  Future<WorkoutExerciseRow> _requireRow(String id) async {
    final row = await (_database.select(_database.workoutExercises)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Workout exercise not found: $id.');
    }
    return row;
  }
}

class ExerciseGroupRepository {
  const ExerciseGroupRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> create(
    ExerciseGroupDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _create(draft, context));
  }

  Future<void> update(
    String id, {
    required String name,
    required String colorHex,
    required List<String> workoutExerciseIds,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(
      () => _update(
        id,
        name: name,
        colorHex: colorHex,
        workoutExerciseIds: workoutExerciseIds,
        context: context,
      ),
    );
  }

  /// Links neighboring workout exercises into one Exercise Group.
  ///
  /// Repeated calls extend an existing group, and linking the boundary between
  /// two existing groups merges them. Members are always ordered by the
  /// Workout's exercise order so set logging advances predictably and wraps
  /// from the final member back to the first.
  Future<void> linkAdjacent({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final workoutExercises = await _requireAdjacentActiveWorkoutExercises(
        workoutId: workoutId,
        firstWorkoutExerciseId: firstWorkoutExerciseId,
        secondWorkoutExerciseId: secondWorkoutExerciseId,
      );

      final groups = await listActiveForWorkout(workoutId);
      final groupByWorkoutExerciseId = <String, ExerciseGroupRecord>{
        for (final group in groups)
          for (final memberId in group.workoutExerciseIds) memberId: group,
      };
      final firstGroup = groupByWorkoutExerciseId[firstWorkoutExerciseId];
      final secondGroup = groupByWorkoutExerciseId[secondWorkoutExerciseId];
      if (firstGroup != null && firstGroup.id == secondGroup?.id) {
        return;
      }

      final linkedIds = <String>{
        firstWorkoutExerciseId,
        secondWorkoutExerciseId,
        ...?firstGroup?.workoutExerciseIds,
        ...?secondGroup?.workoutExerciseIds,
      };
      final orderedLinkedIds = workoutExercises
          .where((exercise) => linkedIds.contains(exercise.id))
          .map((exercise) => exercise.id)
          .toList(growable: false);
      final primaryGroup = firstGroup ?? secondGroup;
      if (primaryGroup == null) {
        await _create(
          ExerciseGroupDraft(
            workoutId: workoutId,
            name: _nextGroupName(groups, baseName: 'Superset'),
            colorHex: _nextGroupColor(groups),
            workoutExerciseIds: orderedLinkedIds,
          ),
          context,
        );
        return;
      }

      final secondaryGroup = firstGroup != null && secondGroup != null
          ? (primaryGroup.id == firstGroup.id ? secondGroup : firstGroup)
          : null;
      if (secondaryGroup != null) {
        await _softDeleteGroup(secondaryGroup.id, context);
      }
      await _update(
        primaryGroup.id,
        name: primaryGroup.name,
        colorHex: primaryGroup.colorHex,
        workoutExerciseIds: orderedLinkedIds,
        context: context,
      );
    });
  }

  /// Removes the Exercise Group link between neighboring Workout exercises.
  ///
  /// Removing an outside link leaves the remaining members grouped. Removing
  /// a link from the middle of a longer circuit splits it into two groups when
  /// both sides still contain at least two exercises. A two-member group is
  /// removed entirely.
  Future<void> unlinkAdjacent({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final workoutExercises = await _requireAdjacentActiveWorkoutExercises(
        workoutId: workoutId,
        firstWorkoutExerciseId: firstWorkoutExerciseId,
        secondWorkoutExerciseId: secondWorkoutExerciseId,
      );

      final groups = await listActiveForWorkout(workoutId);
      final group = groups
          .where(
            (candidate) =>
                candidate.workoutExerciseIds.contains(firstWorkoutExerciseId) &&
                candidate.workoutExerciseIds.contains(secondWorkoutExerciseId),
          )
          .firstOrNull;
      if (group == null) {
        return;
      }

      final orderedGroupIds = workoutExercises
          .where((exercise) => group.workoutExerciseIds.contains(exercise.id))
          .map((exercise) => exercise.id)
          .toList(growable: false);
      final groupFirstIndex = orderedGroupIds.indexOf(firstWorkoutExerciseId);
      final groupSecondIndex = orderedGroupIds.indexOf(secondWorkoutExerciseId);
      if ((groupFirstIndex - groupSecondIndex).abs() != 1) {
        throw StateError(
          'Linked Workout exercises must be adjacent in their Exercise Group.',
        );
      }

      final splitIndex = groupFirstIndex < groupSecondIndex
          ? groupFirstIndex + 1
          : groupSecondIndex + 1;
      final beforeLink = orderedGroupIds.sublist(0, splitIndex);
      final afterLink = orderedGroupIds.sublist(splitIndex);
      final beforeSurvives = beforeLink.length >= 2;
      final afterSurvives = afterLink.length >= 2;

      if (!beforeSurvives && !afterSurvives) {
        await _softDeleteGroup(group.id, context);
        return;
      }

      final retainedIds = beforeSurvives ? beforeLink : afterLink;
      await _update(
        group.id,
        name: group.name,
        colorHex: group.colorHex,
        workoutExerciseIds: retainedIds,
        context: context,
      );
      if (beforeSurvives && afterSurvives) {
        await _create(
          ExerciseGroupDraft(
            workoutId: workoutId,
            name: _nextGroupName(
              groups,
              baseName: group.name,
              firstSuffix: 2,
            ),
            colorHex: _nextGroupColor(
              groups,
              excludedColorHex: group.colorHex,
            ),
            workoutExerciseIds: afterLink,
          ),
          context,
        );
      }
    });
  }

  Future<ExerciseGroupRecord?> getById(String id) async {
    final row = await (_database.select(_database.exerciseGroups)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      return null;
    }

    final memberRows = await _activeExerciseGroupMemberQuery(groupId: id).get();
    return _exerciseGroupFromRow(row, memberRows);
  }

  Future<List<ExerciseGroupRecord>> listActiveForWorkout(
    String workoutId,
  ) async {
    final rows = await _activeExerciseGroupQuery(workoutId: workoutId).get();
    final groupIds = rows.map((row) => row.id).toSet();
    final memberRows = groupIds.isEmpty
        ? <ExerciseGroupMemberRow>[]
        : await _activeExerciseGroupMemberQuery(groupIds: groupIds).get();
    return _exerciseGroupsFromRows(rows, memberRows);
  }

  Stream<List<ExerciseGroupRecord>> watchActiveForWorkout(String workoutId) {
    return watchActiveForWorkoutIds(<String>{workoutId});
  }

  Stream<List<ExerciseGroupRecord>> watchActiveForWorkoutIds(
    Set<String> workoutIds,
  ) {
    if (workoutIds.isEmpty) {
      return Stream<List<ExerciseGroupRecord>>.value(
        const <ExerciseGroupRecord>[],
      );
    }
    late final StreamSubscription<List<ExerciseGroupRow>> groupSubscription;
    StreamSubscription<List<ExerciseGroupMemberRow>>? memberSubscription;
    final controller = StreamController<List<ExerciseGroupRecord>>();
    List<ExerciseGroupRow>? latestGroups;
    List<ExerciseGroupMemberRow>? latestMembers;
    List<String> watchedGroupIds = const <String>[];
    List<ExerciseGroupRow>? emittedGroups;
    List<ExerciseGroupMemberRow>? emittedMembers;
    var memberSubscriptionVersion = 0;

    void emitIfReady() {
      final groups = latestGroups;
      final members = latestMembers;
      if (groups == null || members == null) {
        return;
      }
      if (_sameRowList(emittedGroups, groups) &&
          _sameRowList(emittedMembers, members)) {
        return;
      }

      emittedGroups = groups;
      emittedMembers = members;
      controller.add(_exerciseGroupsFromRows(groups, members));
    }

    void watchMembersFor(List<ExerciseGroupRow> groups) {
      final groupIds = groups.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedGroupIds, groupIds) && latestMembers != null) {
        emitIfReady();
        return;
      }

      watchedGroupIds = groupIds;
      latestMembers = null;
      final version = ++memberSubscriptionVersion;
      memberSubscription?.cancel().ignore();
      memberSubscription = null;
      if (groupIds.isEmpty) {
        latestMembers = const <ExerciseGroupMemberRow>[];
        emitIfReady();
        return;
      }

      memberSubscription = _activeExerciseGroupMemberQuery(
        groupIds: groupIds.toSet(),
      ).watch().listen(
        (rows) {
          if (version != memberSubscriptionVersion ||
              _sameRowList(latestMembers, rows)) {
            return;
          }
          latestMembers = rows;
          emitIfReady();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (version == memberSubscriptionVersion) {
            controller.addError(error, stackTrace);
          }
        },
      );
    }

    void handleGroups(List<ExerciseGroupRow> rows) {
      if (_sameRowList(latestGroups, rows)) {
        watchMembersFor(rows);
        return;
      }
      latestGroups = rows;
      watchMembersFor(rows);
    }

    controller.onListen = () {
      groupSubscription =
          _activeExerciseGroupQuery(workoutIds: workoutIds).watch().listen(
                handleGroups,
                onError: controller.addError,
              );
    };
    controller.onCancel = () async {
      memberSubscriptionVersion++;
      await groupSubscription.cancel();
      await memberSubscription?.cancel();
    };

    return controller.stream;
  }

  SimpleSelectStatement<$ExerciseGroupsTable, ExerciseGroupRow>
      _activeExerciseGroupQuery({
    String? workoutId,
    Set<String>? workoutIds,
  }) {
    assert(workoutId == null || workoutIds == null);
    final query = _database.select(_database.exerciseGroups)
      ..where((row) => row.deletedAt.isNull());
    if (workoutId != null) {
      query.where((row) => row.workoutId.equals(workoutId));
    } else if (workoutIds != null) {
      query.where((row) => row.workoutId.isIn(workoutIds));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.workoutId),
      (row) => OrderingTerm.asc(row.position),
    ]);
    return query;
  }

  SimpleSelectStatement<$ExerciseGroupMembersTable, ExerciseGroupMemberRow>
      _activeExerciseGroupMemberQuery({
    String? groupId,
    Set<String>? groupIds,
  }) {
    assert(groupId == null || groupIds == null);
    final query = _database.select(_database.exerciseGroupMembers)
      ..where((row) => row.deletedAt.isNull());
    if (groupId != null) {
      query.where((row) => row.groupId.equals(groupId));
    }
    if (groupIds != null) {
      query.where((row) => row.groupId.isIn(groupIds));
    }
    query.orderBy([
      (row) => OrderingTerm.asc(row.groupId),
      (row) => OrderingTerm.asc(row.position),
    ]);
    return query;
  }

  Future<void> _update(
    String id, {
    required String name,
    required String colorHex,
    required List<String> workoutExerciseIds,
    required WriteContext context,
  }) async {
    final before = await _requireRow(id);
    if (before.deletedAt != null) {
      throw StateError('Exercise group is deleted: $id.');
    }

    final normalizedName = _normalizeGroupNameForStorage(name);
    final normalizedColorHex = _normalizeColorHex(colorHex);
    await _requireActiveWorkoutExerciseRows(
      workoutId: before.workoutId,
      workoutExerciseIds: workoutExerciseIds,
      groupId: id,
    );

    if (before.name != normalizedName ||
        before.colorHex != normalizedColorHex) {
      await (_database.update(_database.exerciseGroups)
            ..where((row) => row.id.equals(id)))
          .write(
        ExerciseGroupsCompanion(
          name: Value<String>(normalizedName),
          colorHex: Value<String>(normalizedColorHex),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseGroupsTable,
        entityId: id,
        beforeImage: _exerciseGroupImage(before),
        afterImage: _exerciseGroupImage(after),
      );
    }

    await _replaceMembers(id, workoutExerciseIds, context);
  }

  Future<List<WorkoutExerciseRecord>> _requireAdjacentActiveWorkoutExercises({
    required String workoutId,
    required String firstWorkoutExerciseId,
    required String secondWorkoutExerciseId,
  }) async {
    final workoutExercises =
        await _repositories.workoutExercises.listActiveForWorkout(workoutId);
    final firstIndex = workoutExercises.indexWhere(
      (exercise) => exercise.id == firstWorkoutExerciseId,
    );
    final secondIndex = workoutExercises.indexWhere(
      (exercise) => exercise.id == secondWorkoutExerciseId,
    );
    if (firstIndex == -1 ||
        secondIndex == -1 ||
        (firstIndex - secondIndex).abs() != 1) {
      throw ArgumentError(
        'Superset links require two adjacent active Workout exercises.',
      );
    }
    return workoutExercises;
  }

  Future<void> _softDeleteGroup(
    String groupId,
    WriteContext context,
  ) async {
    final group = await _requireRow(groupId);
    final members =
        await _activeExerciseGroupMemberQuery(groupId: groupId).get();
    for (final member in members) {
      await _repositories.workoutSessions
          ._softDeleteExerciseGroupMember(member, context);
    }
    await _repositories.workoutSessions._softDeleteExerciseGroup(
      group,
      context,
    );
  }

  Future<void> _reconcileAfterWorkoutExerciseReorder({
    required String workoutId,
    required List<String> orderedWorkoutExerciseIds,
    required WriteContext context,
  }) async {
    final groups = await listActiveForWorkout(workoutId);
    for (final group in groups) {
      final memberIds = group.workoutExerciseIds.toSet();
      final runs = <List<String>>[];
      var currentRun = <String>[];
      for (final workoutExerciseId in orderedWorkoutExerciseIds) {
        if (memberIds.contains(workoutExerciseId)) {
          currentRun.add(workoutExerciseId);
          continue;
        }
        if (currentRun.isNotEmpty) {
          runs.add(currentRun);
          currentRun = <String>[];
        }
      }
      if (currentRun.isNotEmpty) {
        runs.add(currentRun);
      }

      final survivingRuns =
          runs.where((run) => run.length >= 2).toList(growable: false);
      if (survivingRuns.isEmpty) {
        await _softDeleteGroup(group.id, context);
        continue;
      }

      await _update(
        group.id,
        name: group.name,
        colorHex: group.colorHex,
        workoutExerciseIds: survivingRuns.first,
        context: context,
      );
      for (var index = 1; index < survivingRuns.length; index += 1) {
        final activeGroups = await listActiveForWorkout(workoutId);
        await _create(
          ExerciseGroupDraft(
            workoutId: workoutId,
            name: _nextGroupName(
              activeGroups,
              baseName: group.name,
              firstSuffix: index + 1,
            ),
            colorHex: _nextGroupColor(
              activeGroups,
              excludedColorHex: group.colorHex,
            ),
            workoutExerciseIds: survivingRuns[index],
          ),
          context,
        );
      }
    }
  }

  String _nextGroupColor(
    Iterable<ExerciseGroupRecord> groups, {
    String? excludedColorHex,
  }) {
    final unavailableColors = groups.map((group) => group.colorHex).toSet();
    if (excludedColorHex != null) {
      unavailableColors.add(excludedColorHex);
    }
    return _categoryColorPalette.firstWhere(
      (colorHex) => !unavailableColors.contains(colorHex),
      orElse: () => _categoryColorPalette.firstWhere(
        (colorHex) => colorHex != excludedColorHex,
        orElse: () => _categoryColorPalette.first,
      ),
    );
  }

  String _nextGroupName(
    Iterable<ExerciseGroupRecord> groups, {
    required String baseName,
    int firstSuffix = 1,
  }) {
    final activeNames = groups.map((group) => group.name).toSet();
    var suffix = firstSuffix;
    while (activeNames.contains('$baseName $suffix')) {
      suffix += 1;
    }
    return '$baseName $suffix';
  }

  Future<String> _create(
    ExerciseGroupDraft draft,
    WriteContext context,
  ) async {
    final workoutExerciseRows = await _requireActiveWorkoutExerciseRows(
      workoutId: draft.workoutId,
      workoutExerciseIds: draft.workoutExerciseIds,
    );
    final activeGroups =
        await _activeExerciseGroupQuery(workoutId: draft.workoutId).get();
    final id = _repositories._ids.create(context.timestamp);

    await _database.into(_database.exerciseGroups).insert(
          ExerciseGroupsCompanion.insert(
            id: id,
            workoutId: draft.workoutId,
            name: _normalizeGroupNameForStorage(draft.name),
            colorHex: _normalizeColorHex(draft.colorHex),
            position: _nextPosition(activeGroups, (row) => row.position),
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.exerciseGroupsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _exerciseGroupImage(after),
    );

    for (var index = 0; index < workoutExerciseRows.length; index += 1) {
      final memberId = _repositories._ids.create(context.timestamp);
      await _database.into(_database.exerciseGroupMembers).insert(
            ExerciseGroupMembersCompanion.insert(
              id: memberId,
              groupId: id,
              workoutExerciseId: workoutExerciseRows[index].id,
              position: index,
              updatedAt: context.timestamp,
            ),
          );
      final member = await _requireMemberRow(memberId);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseGroupMembersTable,
        entityId: memberId,
        beforeImage: null,
        afterImage: _exerciseGroupMemberImage(member),
      );
    }

    return id;
  }

  Future<List<WorkoutExerciseRow>> _requireActiveWorkoutExerciseRows({
    required String workoutId,
    required List<String> workoutExerciseIds,
    String? groupId,
  }) async {
    final uniqueIds = workoutExerciseIds.toSet();
    if (workoutExerciseIds.length < 2 ||
        uniqueIds.length != workoutExerciseIds.length) {
      throw ArgumentError.value(
        workoutExerciseIds,
        'workoutExerciseIds',
        'Exercise groups require at least two unique workout exercises.',
      );
    }

    final rows = await (_database.select(_database.workoutExercises)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.workoutId.equals(workoutId) &
                row.id.isIn(workoutExerciseIds),
          ))
        .get();
    final rowsById = <String, WorkoutExerciseRow>{
      for (final row in rows) row.id: row,
    };
    if (!uniqueIds.every(rowsById.containsKey)) {
      throw ArgumentError.value(
        workoutExerciseIds,
        'workoutExerciseIds',
        'All group members must be active exercises on the same workout.',
      );
    }

    await _ensureMembersAvailable(
      workoutId: workoutId,
      workoutExerciseIds: uniqueIds,
      groupId: groupId,
    );

    return <WorkoutExerciseRow>[
      for (final id in workoutExerciseIds) rowsById[id]!,
    ];
  }

  Future<void> _ensureMembersAvailable({
    required String workoutId,
    required Set<String> workoutExerciseIds,
    String? groupId,
  }) async {
    final activeGroups =
        await _activeExerciseGroupQuery(workoutId: workoutId).get();
    final otherGroupIds = activeGroups
        .where((group) => group.id != groupId)
        .map((group) => group.id)
        .toSet();
    if (otherGroupIds.isEmpty) {
      return;
    }

    final activeMembers =
        await _activeExerciseGroupMemberQuery(groupIds: otherGroupIds).get();
    final duplicate = activeMembers.any(
      (member) => workoutExerciseIds.contains(member.workoutExerciseId),
    );
    if (duplicate) {
      throw ArgumentError.value(
        workoutExerciseIds.toList(growable: false),
        'workoutExerciseIds',
        'Workout exercises can only belong to one active group.',
      );
    }
  }

  Future<void> _replaceMembers(
    String groupId,
    List<String> workoutExerciseIds,
    WriteContext context,
  ) async {
    final activeRows =
        await _activeExerciseGroupMemberQuery(groupId: groupId).get();
    final activeByWorkoutExerciseId = <String, ExerciseGroupMemberRow>{
      for (final row in activeRows) row.workoutExerciseId: row,
    };
    final targetIds = workoutExerciseIds.toSet();

    for (final row in activeRows) {
      if (!targetIds.contains(row.workoutExerciseId)) {
        await (_database.update(_database.exerciseGroupMembers)
              ..where((table) => table.id.equals(row.id)))
            .write(
          ExerciseGroupMembersCompanion(
            updatedAt: Value<DateTime>(context.timestamp),
            deletedAt: Value<DateTime?>(context.timestamp),
          ),
        );
        final after = await _requireMemberRow(row.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.exerciseGroupMembersTable,
          entityId: row.id,
          beforeImage: _exerciseGroupMemberImage(row),
          afterImage: _exerciseGroupMemberImage(after),
        );
      }
    }

    for (var index = 0; index < workoutExerciseIds.length; index += 1) {
      final workoutExerciseId = workoutExerciseIds[index];
      final existing = activeByWorkoutExerciseId[workoutExerciseId];
      if (existing == null) {
        final memberId = _repositories._ids.create(context.timestamp);
        await _database.into(_database.exerciseGroupMembers).insert(
              ExerciseGroupMembersCompanion.insert(
                id: memberId,
                groupId: groupId,
                workoutExerciseId: workoutExerciseId,
                position: index,
                updatedAt: context.timestamp,
              ),
            );
        final after = await _requireMemberRow(memberId);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.exerciseGroupMembersTable,
          entityId: memberId,
          beforeImage: null,
          afterImage: _exerciseGroupMemberImage(after),
        );
        continue;
      }

      if (existing.position == index) {
        continue;
      }

      await (_database.update(_database.exerciseGroupMembers)
            ..where((table) => table.id.equals(existing.id)))
          .write(
        ExerciseGroupMembersCompanion(
          position: Value<int>(index),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireMemberRow(existing.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.exerciseGroupMembersTable,
        entityId: existing.id,
        beforeImage: _exerciseGroupMemberImage(existing),
        afterImage: _exerciseGroupMemberImage(after),
      );
    }
  }

  Future<ExerciseGroupRow> _requireRow(String id) async {
    final row = await (_database.select(_database.exerciseGroups)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Exercise group not found: $id.');
    }
    return row;
  }

  Future<ExerciseGroupMemberRow> _requireMemberRow(String id) async {
    final row = await (_database.select(_database.exerciseGroupMembers)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Exercise group member not found: $id.');
    }
    return row;
  }
}

class RestTimerRepository {
  const RestTimerRepository._(this._repositories);

  /// The rest when nothing gives one; the Training Screen's Rest after
  /// falls back to the same value (`restShownFor`).
  static const defaultDuration = defaultRestAfter;
  static const defaultAlertVolume = 1.0;

  /// How long before the deadline the 3-2-1 prepare cue plays; [adjust]
  /// clears `prepareAlertFiredAt` when more than this remains.
  static const prepareCueLead = Duration(seconds: 3);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> start(
    RestTimerDraft draft, {
    String actor = 'app',
    String? batchId,
    DateTime? now,
  }) {
    if (draft.duration <= Duration.zero) {
      throw ArgumentError.value(
        draft.duration,
        'duration',
        'Rest timer duration must be positive.',
      );
    }

    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final startedAt = (now ?? DateTime.now()).toUtc();
    final alertVolume = _normalizeAlertVolume(draft.alertVolume);

    return _database.transaction(() async {
      await _cancelCurrentForWorkout(draft.workoutId, context);

      final id = _repositories._ids.create(context.timestamp);
      await _database.into(_database.restTimers).insert(
            RestTimersCompanion.insert(
              id: id,
              workoutId: Value<String?>(draft.workoutId),
              sourceSetId: Value<String?>(draft.sourceSetId),
              startedAt: startedAt,
              deadlineAt: startedAt.add(draft.duration),
              durationSeconds: draft.duration.inSeconds,
              alertVolume: Value<double>(alertVolume),
              status: Value<String>(RestTimerStatus.running.name),
              updatedAt: context.timestamp,
            ),
          );

      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.restTimersTable,
        entityId: id,
        beforeImage: null,
        afterImage: _restTimerImage(after),
      );

      return id;
    });
  }

  /// Starts the rest after [set], for its planned rest or [defaultDuration].
  ///
  /// A planned rest of zero means the plan wants no rest after this Set (the
  /// first member of a superset, say), so no timer starts and this returns
  /// null; a timer already running for the Workout is left as it is. The
  /// Template editor accepts a zero rest, so this case must not reach
  /// [start], which rejects it.
  Future<String?> startForSet(
    LoggedSetRecord set, {
    Duration defaultDuration = RestTimerRepository.defaultDuration,
    double alertVolume = defaultAlertVolume,
    String actor = 'app',
    String? batchId,
    DateTime? now,
  }) async {
    final plannedRestAfter = set.plannedRestAfter;
    if (plannedRestAfter != null && plannedRestAfter <= Duration.zero) {
      return null;
    }
    return start(
      RestTimerDraft(
        workoutId: set.workoutId,
        sourceSetId: set.id,
        duration: set.plannedRestAfter ?? defaultDuration,
        alertVolume: alertVolume,
      ),
      actor: actor,
      batchId: batchId,
      now: now,
    );
  }

  Future<void> cancel(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      await _writeCanceled(before, context);
    });
  }

  /// Cancels the Workout's current rest timer when it is still running
  /// (one that already ended is left as it is), and returns its id so the
  /// caller can cancel the timer's background schedule, which lives outside
  /// the database. Null when no rest runs. Read and write share one
  /// transaction, so a caller that wraps this with another write (Finish
  /// Workout's `endedAt`) commits both or neither.
  Future<String?> cancelRunningForWorkout(
    String workoutId, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final rows = await _currentForWorkoutQuery(workoutId).get();
      if (rows.isEmpty || rows.first.status != RestTimerStatus.running.name) {
        return null;
      }
      await _writeCanceled(rows.first, context);
      return rows.first.id;
    });
  }

  Future<void> markAlertFired(
    String id, {
    String actor = 'app',
    String? batchId,
    DateTime? now,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final firedAt = (now ?? DateTime.now()).toUtc();

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.alertFiredAt != null) {
        return;
      }

      await (_database.update(_database.restTimers)
            ..where((row) => row.id.equals(id)))
          .write(
        RestTimersCompanion(
          status: Value<String>(RestTimerStatus.expired.name),
          alertFiredAt: Value<DateTime?>(firedAt),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.restTimersTable,
        entityId: id,
        beforeImage: _restTimerImage(before),
        afterImage: _restTimerImage(after),
      );
    });
  }

  Future<void> updateAlertVolume(
    String id, {
    required double alertVolume,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final normalized = _normalizeAlertVolume(alertVolume);

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.alertVolume == normalized) {
        return;
      }

      await (_database.update(_database.restTimers)
            ..where((row) => row.id.equals(id)))
          .write(
        RestTimersCompanion(
          alertVolume: Value<double>(normalized),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.restTimersTable,
        entityId: id,
        beforeImage: _restTimerImage(before),
        afterImage: _restTimerImage(after),
      );
    });
  }

  /// The rest strip's −15 s / +15 s: moves a running timer's `deadlineAt`
  /// and `durationSeconds` by [delta].
  ///
  /// `durationSeconds` stays at least 1. A new deadline at or before [now]
  /// becomes [now], rounded up to a whole second, so the strip plays and marks
  /// the end at once, as for a timer that ran out. The column stores whole
  /// seconds: rounded down, the deadline could land more than `cueArmLimit`
  /// behind the clock by the time the row reaches the strip, and that end
  /// would have no cue at all. When more than 3 s remain afterwards
  /// `prepareAlertFiredAt` is cleared. A timer that is no longer running (it
  /// expired or was stopped while the tap was in flight) is left as it is.
  Future<void> adjust(
    String id,
    Duration delta, {
    String actor = 'app',
    String? batchId,
    DateTime? now,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final adjustedAt = (now ?? DateTime.now()).toUtc();

    return _database.transaction(() async {
      final before = await _requireRow(id);
      if (before.deletedAt != null ||
          before.status != RestTimerStatus.running.name) {
        return;
      }

      final shifted = before.deadlineAt.toUtc().add(delta);
      final deadlineAt = shifted.isAfter(adjustedAt)
          ? shifted
          : _ceilToWholeSecond(adjustedAt);
      final durationSeconds =
          math.max(1, before.durationSeconds + delta.inSeconds);
      final clearsPrepareCue =
          deadlineAt.difference(adjustedAt) > prepareCueLead;

      await (_database.update(_database.restTimers)
            ..where((row) => row.id.equals(id)))
          .write(
        RestTimersCompanion(
          deadlineAt: Value<DateTime>(deadlineAt),
          durationSeconds: Value<int>(durationSeconds),
          prepareAlertFiredAt: clearsPrepareCue
              ? const Value<DateTime?>(null)
              : const Value<DateTime?>.absent(),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.restTimersTable,
        entityId: id,
        beforeImage: _restTimerImage(before),
        afterImage: _restTimerImage(after),
      );
    });
  }

  static DateTime _ceilToWholeSecond(DateTime time) {
    final past = time.microsecondsSinceEpoch % Duration.microsecondsPerSecond;
    return past == 0
        ? time
        : time
            .add(Duration(microseconds: Duration.microsecondsPerSecond - past));
  }

  Future<RestTimerRecord?> getById(String id) async {
    final row = await (_database.select(_database.restTimers)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _restTimerFromRow(row);
  }

  Future<RestTimerRecord?> getCurrentForWorkout(String workoutId) async {
    final rows = await _currentForWorkoutQuery(workoutId).get();
    return rows.isEmpty ? null : _restTimerFromRow(rows.first);
  }

  Stream<RestTimerRecord?> watchCurrentForWorkout(String workoutId) {
    return _currentForWorkoutQuery(workoutId).watch().map(
          (rows) => rows.isEmpty ? null : _restTimerFromRow(rows.first),
        );
  }

  SimpleSelectStatement<$RestTimersTable, RestTimerRow> _currentForWorkoutQuery(
      String workoutId) {
    final query = _database.select(_database.restTimers)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.workoutId.equals(workoutId) &
            row.status.equals(RestTimerStatus.canceled.name).not(),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.updatedAt),
        (row) => OrderingTerm.desc(row.startedAt),
      ])
      ..limit(1);
    return query;
  }

  Future<void> _cancelCurrentForWorkout(
    String? workoutId,
    WriteContext context,
  ) async {
    if (workoutId == null) {
      return;
    }

    final rows = await _currentForWorkoutQuery(workoutId).get();
    for (final row in rows) {
      await _writeCanceled(row, context);
    }
  }

  Future<void> _writeCanceled(
    RestTimerRow before,
    WriteContext context,
  ) async {
    if (before.deletedAt != null ||
        before.status == RestTimerStatus.canceled.name) {
      return;
    }

    await (_database.update(_database.restTimers)
          ..where((row) => row.id.equals(before.id)))
        .write(
      RestTimersCompanion(
        status: Value<String>(RestTimerStatus.canceled.name),
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _requireRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.restTimersTable,
      entityId: before.id,
      beforeImage: _restTimerImage(before),
      afterImage: _restTimerImage(after),
    );
  }

  Future<RestTimerRow> _requireRow(String id) async {
    final row = await (_database.select(_database.restTimers)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Rest timer not found: $id.');
    }
    return row;
  }
}

class LoggedSetRepository {
  const LoggedSetRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<String> create(
    LoggedSetDraft draft, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() => _create(draft, context));
  }

  Future<SetValidationResult> validateEntry(LoggedSetDraft draft) {
    return _validateDraft(draft);
  }

  Future<void> applySyncImage({
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final before = await (_database.select(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .getSingleOrNull();
      final localBeforeImage = before == null ? null : _loggedSetImage(before);

      await _ensureSyncWorkoutParent(image, deviceId: deviceId);
      await _database.into(_database.loggedSets).insertOnConflictUpdate(
            _loggedSetSyncCompanionFromImage(
              image,
              syncDeviceId: deviceId,
            ),
          );

      final after = await _requireRow(id);
      final localAfterImage = _loggedSetImage(after);
      if (localBeforeImage != null &&
          _activityImagesEqual(localBeforeImage, localAfterImage)) {
        return;
      }
      final normalizedActivityBeforeImage = activityBeforeImage == null
          ? null
          : _loggedSetActivityImageFromSyncImage(activityBeforeImage);
      final normalizedActivityAfterImage = activityAfterImage == null
          ? null
          : _loggedSetActivityImageFromSyncImage(activityAfterImage);

      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: id,
        beforeImage: normalizedActivityBeforeImage ?? localBeforeImage,
        afterImage: normalizedActivityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  Future<void> _ensureSyncWorkoutParent(
    Map<String, Object?> image, {
    required String deviceId,
  }) async {
    final workoutStartedAt = _activityNullableDateTime(
      image,
      'workout_started_at',
    );
    final workoutTimezone = _activityNullableString(
      image,
      'workout_timezone',
    );
    if (workoutStartedAt == null || workoutTimezone == null) {
      return;
    }

    final workoutId = _activityRequiredString(image, 'workout_id');
    final existing = await (_database.select(_database.workoutSessions)
          ..where((row) => row.id.equals(workoutId)))
        .getSingleOrNull();
    if (existing != null) {
      return;
    }

    await _database.into(_database.workoutSessions).insert(
          WorkoutSessionsCompanion.insert(
            id: workoutId,
            startedAt: workoutStartedAt,
            timezone: workoutTimezone,
            localDate: Value<String>(
              _activityNullableString(image, 'workout_local_date') ??
                  TrainingDayDate.fromDateTime(workoutStartedAt).storageValue,
            ),
            endedAt: Value<DateTime?>(
              _activityNullableDateTime(image, 'workout_ended_at'),
            ),
            comment: Value<String?>(
              _activityNullableString(image, 'workout_comment'),
            ),
            syncDeviceId: Value<String?>(deviceId),
            syncPreviouslySynced: const Value<bool>(true),
            updatedAt: _activityRequiredDateTime(image, 'updated_at'),
            deletedAt: Value<DateTime?>(
              _activityNullableDateTime(image, 'deleted_at'),
            ),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  Future<void> updateValues(
    String id, {
    required LoggedSet values,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      final validation = await _validateValuesForExercise(
        exerciseId: before.exerciseId,
        values: values.values.values,
        rpe: before.rpe,
        side: before.side,
      );
      validation.throwIfRejected();

      final columns = _setColumns(values);
      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .write(
        _loggedSetValueCompanion(
          columns,
          updatedAt: context.timestamp,
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: id,
        beforeImage: _loggedSetImage(before),
        afterImage: _loggedSetImage(after),
      );
    });
  }

  Future<void> updateAnnotations(
    String id, {
    String? comment,
    SetSide? side,
    double? rpe,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      final normalizedComment = _normalizeOptionalText(comment);
      final normalizedSide = side?.name;
      final validation = await _validateValuesForExercise(
        exerciseId: before.exerciseId,
        values: _loggedSetValuesFromRow(before).values.values,
        rpe: rpe,
        side: normalizedSide,
      );
      validation.throwIfRejected();

      if (before.comment == normalizedComment &&
          before.side == normalizedSide &&
          before.rpe == rpe) {
        return;
      }

      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .write(
        LoggedSetsCompanion(
          comment: Value<String?>(normalizedComment),
          side: Value<String?>(normalizedSide),
          rpe: Value<double?>(rpe),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: id,
        beforeImage: _loggedSetImage(before),
        afterImage: _loggedSetImage(after),
      );
    });
  }

  Future<void> softDelete(
    String id, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .write(
        LoggedSetsCompanion(
          updatedAt: Value<DateTime>(context.timestamp),
          deletedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: id,
        beforeImage: _loggedSetImage(before),
        afterImage: _loggedSetImage(after),
      );
    });
  }

  Future<void> setCompleted(
    String id, {
    required bool isCompleted,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .write(
        LoggedSetsCompanion(
          isCompleted: Value<bool>(isCompleted),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: id,
        beforeImage: _loggedSetImage(before),
        afterImage: _loggedSetImage(after),
      );
    });
  }

  /// The Training Screen's Log set: performs the Current Set (or a new Set)
  /// with the form's values and carries its new load, placeholder values or
  /// changed rest forward to the later Planned Sets (`carryForwardFor`).
  ///
  /// One transaction, and every touched row gets exactly one update and one
  /// Activity Log entry under [batchId], so `undoBatch(batchId)` reverses the
  /// whole action (the Set back to planned, or a new one removed, and every
  /// carry target restored) without conflicts.
  ///
  /// A Current Set that is already complete, deleted or gone is a silent
  /// no-op (`alreadyLogged`): a second tap, or another device logged it.
  /// `performedAt` becomes the completion time, unlike [setCompleted], which
  /// leaves the time the Set was planned. `plannedRestAfter` is written only
  /// when the rest changed, so an untouched Template rest of null stays null
  /// and never shows as Template divergence.
  Future<LogSetResult> logSet(
    LogSetRequest request, {
    required String batchId,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    final currentSetId = request.currentSetId;

    return _database.transaction(() async {
      if (currentSetId == null) {
        final ids = await _appendToWorkout(
          request.workoutId,
          <LoggedSetDraft>[
            LoggedSetDraft(
              workoutId: request.workoutId,
              exerciseId: request.exerciseId,
              position: 0,
              values: request.values,
              plannedRestAfter: request.restChanged ? request.rest : null,
              performedAt: context.timestamp,
              isCompleted: true,
              comment: request.comment,
              side: request.side,
              rpe: request.rpe,
            ),
          ],
          context,
        );
        return LogSetResult(
          setId: ids.single,
          carriedCount: 0,
          alreadyLogged: false,
        );
      }

      final before = await (_database.select(_database.loggedSets)
            ..where((row) => row.id.equals(currentSetId)))
          .getSingleOrNull();
      if (before == null || before.deletedAt != null || before.isCompleted) {
        return LogSetResult(
          setId: currentSetId,
          carriedCount: 0,
          alreadyLogged: true,
        );
      }
      if (before.workoutId != request.workoutId ||
          before.exerciseId != request.exerciseId) {
        throw ArgumentError.value(
          currentSetId,
          'currentSetId',
          'The Current Set must belong to the requested Workout and Exercise.',
        );
      }

      final normalizedSide = request.side?.name;
      final validation = await _validateValuesForExercise(
        exerciseId: before.exerciseId,
        values: request.values.values.values,
        rpe: request.rpe,
        side: normalizedSide,
      );
      validation.throwIfRejected();

      final exerciseRowById = <String, LoggedSetRow>{
        for (final row
            in await _activeLoggedSetQuery(workoutId: request.workoutId).get())
          if (row.exerciseId == before.exerciseId) row.id: row,
      };
      final targets = carryForwardFor(
        exerciseSets: exerciseRowById.values
            .map(_loggedSetFromRow)
            .toList(growable: false),
        logged: _loggedSetFromRow(before),
        newValues: request.values,
        restChanged: request.restChanged,
        newRest: request.rest,
      );

      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(currentSetId)))
          .write(
        _performedSetCompanion(
          values: request.values,
          comment: request.comment,
          side: normalizedSide,
          rpe: request.rpe,
          restChanged: request.restChanged,
          rest: request.rest,
          updatedAt: context.timestamp,
        ).copyWith(
          isCompleted: const Value<bool>(true),
          performedAt: Value<DateTime?>(context.timestamp),
        ),
      );
      await _appendLoggedSetUpdate(before, context);

      for (final target in targets) {
        // A target takes only the carried dimensions; its others stay.
        final targetBefore = exerciseRowById[target.setId]!;
        final merged = LoggedSet.fromValues(<DimensionId, SetDimensionValue>{
          ..._loggedSetValuesFromRow(targetBefore).values,
          for (final value in target.values) value.dimension: value,
        }.values);
        await (_database.update(_database.loggedSets)
              ..where((row) => row.id.equals(target.setId)))
            .write(
          _loggedSetValueCompanion(
            _setColumns(merged),
            updatedAt: context.timestamp,
          ).copyWith(
            plannedRestAfter: _plannedRestValue(
              changed: target.restChanged,
              rest: target.rest,
            ),
          ),
        );
        await _appendLoggedSetUpdate(targetBefore, context);
      }

      return LogSetResult(
        setId: currentSetId,
        carriedCount: targets.length,
        alreadyLogged: false,
      );
    });
  }

  /// Update mode's save on a Performed Set: values, annotations and (only
  /// when [restChanged]) `plannedRestAfter`, in one row update with one
  /// Activity Log entry. Validated like [updateValues], with the new
  /// annotations. No carry-forward and no timer: fixing a logged Set never
  /// rewrites the plan after it.
  Future<void> updatePerformed(
    String id, {
    required LoggedSet values,
    String? comment,
    SetSide? side,
    double? rpe,
    required bool restChanged,
    Duration? rest,
    required String batchId,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final before = await _requireRow(id);
      final normalizedSide = side?.name;
      final validation = await _validateValuesForExercise(
        exerciseId: before.exerciseId,
        values: values.values.values,
        rpe: rpe,
        side: normalizedSide,
      );
      validation.throwIfRejected();

      await (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(id)))
          .write(
        _performedSetCompanion(
          values: values,
          comment: comment,
          side: normalizedSide,
          rpe: rpe,
          restChanged: restChanged,
          rest: rest,
          updatedAt: context.timestamp,
        ),
      );
      await _appendLoggedSetUpdate(before, context);
    });
  }

  /// The columns Log set and Update both write on a performed Set: its
  /// values, annotations and, only when [restChanged], `plannedRestAfter`.
  LoggedSetsCompanion _performedSetCompanion({
    required LoggedSet values,
    required String? comment,
    required String? side,
    required double? rpe,
    required bool restChanged,
    required Duration? rest,
    required DateTime updatedAt,
  }) {
    return _loggedSetValueCompanion(
      _setColumns(values),
      updatedAt: updatedAt,
    ).copyWith(
      comment: Value<String?>(_normalizeOptionalText(comment)),
      side: Value<String?>(side),
      rpe: Value<double?>(rpe),
      plannedRestAfter: _plannedRestValue(changed: restChanged, rest: rest),
    );
  }

  /// `plannedRestAfter` as written by Log set, Update and carry-forward:
  /// absent unless the rest changed, so an untouched null stays null.
  Value<int?> _plannedRestValue({
    required bool changed,
    required Duration? rest,
  }) {
    return changed ? Value<int?>(rest?.inSeconds) : const Value<int?>.absent();
  }

  /// Adds [drafts] after the Workout's last Set, in order, in one
  /// transaction under one write context (so one batch id): Add set, Add
  /// round and Log set of a new Set. The next position is read once inside
  /// the transaction and each draft takes the one after the previous, so
  /// another writer cannot take a position between two of them and the
  /// Sets stream shows the whole round at once. Each draft's own `position`
  /// is ignored. Returns the new ids in the order of [drafts].
  Future<List<String>> appendToWorkout(
    String workoutId,
    List<LoggedSetDraft> drafts, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(
      () => _appendToWorkout(workoutId, drafts, context),
    );
  }

  Future<List<String>> _appendToWorkout(
    String workoutId,
    List<LoggedSetDraft> drafts,
    WriteContext context,
  ) async {
    var position = await nextPositionForWorkout(workoutId);
    final ids = <String>[];
    for (final draft in drafts) {
      if (draft.workoutId != workoutId) {
        throw ArgumentError.value(
          draft,
          'drafts',
          'Every appended Set must belong to the Workout.',
        );
      }
      ids.add(await _create(draft.copyWith(position: position), context));
      position += 1;
    }
    return ids;
  }

  /// The Remembered Rest of [exerciseId]: the `plannedRestAfter` of its
  /// latest Performed Set that has one, or null.
  ///
  /// Latest by `performedAt` (nulls last), then the Workout's `startedAt`,
  /// then `position`, then `id`, all descending, over Workouts that are not
  /// deleted. A rest of zero is skipped: it is a statement about one plan (go
  /// straight to the next superset member), not a preference for the
  /// exercise, so Off is never remembered. Derived on every read and never
  /// stored; Sets sync, so every device and an Agent see the same answer.
  Future<Duration?> findRememberedRest(String exerciseId) async {
    final sets = _database.loggedSets;
    final workouts = _database.workoutSessions;
    final query = _database.select(sets).join([
      innerJoin(workouts, workouts.id.equalsExp(sets.workoutId)),
    ])
      ..where(
        sets.deletedAt.isNull() &
            sets.isCompleted.equals(true) &
            sets.exerciseId.equals(exerciseId) &
            sets.plannedRestAfter.isBiggerThanValue(0) &
            workouts.deletedAt.isNull(),
      )
      ..orderBy([
        OrderingTerm.asc(sets.performedAt.isNull()),
        OrderingTerm.desc(sets.performedAt),
        OrderingTerm.desc(workouts.startedAt),
        OrderingTerm.desc(sets.position),
        OrderingTerm.desc(sets.id),
      ])
      ..limit(1);
    final row = await query.getSingleOrNull();
    final seconds = row?.readTable(sets).plannedRestAfter;
    return seconds == null ? null : Duration(seconds: seconds);
  }

  /// Appends the Activity Log entry for a Set row just updated from
  /// [before].
  Future<void> _appendLoggedSetUpdate(
    LoggedSetRow before,
    WriteContext context,
  ) async {
    final after = await _requireRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.loggedSetsTable,
      entityId: before.id,
      beforeImage: _loggedSetImage(before),
      afterImage: _loggedSetImage(after),
    );
  }

  Future<void> reorderForWorkoutExercise({
    required String workoutId,
    required String exerciseId,
    required List<String> orderedIds,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final activeRows =
          await _activeLoggedSetQuery(workoutId: workoutId).get();
      final targetRows = activeRows
          .where((row) => row.exerciseId == exerciseId)
          .toList(growable: false);
      final rowById = <String, LoggedSetRow>{
        for (final row in targetRows) row.id: row,
      };
      final uniqueOrderedIds = orderedIds.toSet();
      if (uniqueOrderedIds.length != orderedIds.length ||
          !rowById.keys.toSet().containsAll(orderedIds)) {
        throw ArgumentError.value(
          orderedIds,
          'orderedIds',
          'Reorder ids must belong to the workout exercise exactly once.',
        );
      }

      final positions = targetRows.map((row) => row.position).toList()..sort();
      final reorderedRows = <LoggedSetRow>[
        for (final id in orderedIds) rowById[id]!,
        for (final row in targetRows)
          if (!uniqueOrderedIds.contains(row.id)) row,
      ];
      await _writePositions(reorderedRows, positions, context);
    });
  }

  Future<void> reorderForWorkout({
    required String workoutId,
    required List<String> orderedIds,
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final activeRows =
          await _activeLoggedSetQuery(workoutId: workoutId).get();
      final rowById = <String, LoggedSetRow>{
        for (final row in activeRows) row.id: row,
      };
      final uniqueOrderedIds = orderedIds.toSet();
      if (uniqueOrderedIds.length != orderedIds.length ||
          !rowById.keys.toSet().containsAll(orderedIds)) {
        throw ArgumentError.value(
          orderedIds,
          'orderedIds',
          'Reorder ids must belong to the workout exactly once.',
        );
      }

      final reorderedRows = <LoggedSetRow>[
        for (final id in orderedIds) rowById[id]!,
        for (final row in activeRows)
          if (!uniqueOrderedIds.contains(row.id)) row,
      ];
      await _writePositions(
        reorderedRows,
        List<int>.generate(reorderedRows.length, (index) => index),
        context,
      );
    });
  }

  Future<void> reorder(
    String workoutId,
    List<String> orderedIds, {
    String actor = 'app',
    String? batchId,
  }) {
    return reorderForWorkout(
      workoutId: workoutId,
      orderedIds: orderedIds,
      actor: actor,
      batchId: batchId,
    );
  }

  Future<LoggedSetRecord?> getById(String id) async {
    final row = await (_database.select(_database.loggedSets)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _loggedSetFromRow(row);
  }

  Future<List<LoggedSetRecord>> listActiveForWorkout(String workoutId) async {
    final query = _activeLoggedSetQuery(workoutId: workoutId);
    final rows = await query.get();
    return rows.map(_loggedSetFromRow).toList(growable: false);
  }

  Future<List<LoggedSetRecord>> listActiveForWorkoutIds(
    Set<String> workoutIds,
  ) async {
    if (workoutIds.isEmpty) {
      return const <LoggedSetRecord>[];
    }

    final query = _activeLoggedSetQuery(workoutIds: workoutIds);
    final rows = await query.get();
    return rows.map(_loggedSetFromRow).toList(growable: false);
  }

  Future<List<LoggedSetRecord>> listActiveForExercise(String exerciseId) async {
    final query = _activeLoggedSetQuery(exerciseId: exerciseId);
    final rows = await query.get();
    return rows.map(_loggedSetFromRow).toList(growable: false);
  }

  Future<int> nextPositionForWorkout(String workoutId) async {
    final maxPosition = _database.loggedSets.position.max();
    final query = _database.selectOnly(_database.loggedSets)
      ..addColumns([maxPosition])
      ..where(
        _database.loggedSets.deletedAt.isNull() &
            _database.loggedSets.workoutId.equals(workoutId),
      );
    final row = await query.getSingle();
    return (row.read(maxPosition) ?? -1) + 1;
  }

  Future<List<LoggedSetRecord>> listAllActive() async {
    final query = _activeLoggedSetQuery();
    final rows = await query.get();
    return rows.map(_loggedSetFromRow).toList(growable: false);
  }

  /// The Last Session of each of [exerciseIds] for [current]
  /// (docs/designs/exercise-memory.md, Technical Plan sections 1 and 3).
  ///
  /// The candidates are the exercises' Sets that are not deleted and are
  /// completed, joined to their Workouts and left-joined to each Workout's
  /// active Template Link. Every rule, and every tie-break, lives in
  /// [rememberSets], which the server runs on all the candidates at once;
  /// the app reads them in two steps only because a long history makes one
  /// read too slow for opening an exercise (exerciseOpenMemoryBudget):
  ///
  /// 1. one query lists each exercise's candidate Workouts, with no Sets;
  /// 2. the Sets are read Workout by Workout in the order of
  ///    [_memoryReadOrder], in batches that double, and [rememberSets] runs
  ///    after each batch on every Workout and the Sets read so far. Reading
  ///    stops once it returns a Last Session, or when every Workout is read.
  ///
  /// The order makes the early answer the same as the one over every
  /// candidate: a Workout not yet read is older than every Workout read in
  /// its group, and the Template group (when [current] has a Template) is
  /// read before the rest, so neither tier can pick differently later. An
  /// exercise with no candidate Workouts (or not in the catalog) gets
  /// [RememberedSets.none].
  Future<Map<String, RememberedSets>> rememberSetsFor({
    required MemoryWorkoutRef current,
    required Iterable<String> exerciseIds,
  }) async {
    final ids = exerciseIds.toSet();
    if (ids.isEmpty) {
      return const <String, RememberedSets>{};
    }

    final exerciseRows = await (_database.select(_database.exercises)
          ..where((row) => row.id.isIn(ids)))
        .get();
    final dimensionsByExerciseId = <String, List<DimensionId>>{
      for (final row in exerciseRows)
        row.id: _decodeDimensions(row.dimensionIds).dimensions,
    };

    // Step 1: one row per exercise, Workout and active Template Link,
    // packed into one text column (_MemoryWorkoutRow), with no Sets.
    final placeholders = List<String>.filled(ids.length, '?').join(', ');
    final workoutRows = await _database.customSelect(
      'SELECT '
      'g.exercise_id || char(31) || g.workout_id '
      '|| char(31) || w.started_at '
      "|| char(31) || CASE WHEN w.deleted_at IS NULL THEN '' ELSE 'd' END "
      "|| char(31) || coalesce(l.id, '') "
      "|| char(31) || coalesce(l.workout_template_id, '') AS memory_workout "
      'FROM ('
      'SELECT DISTINCT s.exercise_id, s.workout_id '
      'FROM logged_sets s '
      'WHERE s.exercise_id IN ($placeholders) '
      'AND s.deleted_at IS NULL AND s.is_completed = 1'
      ') g '
      'INNER JOIN workout_sessions w ON w.id = g.workout_id '
      'LEFT OUTER JOIN template_links l '
      'ON l.workout_id = g.workout_id AND l.deleted_at IS NULL',
      variables: <Variable<Object>>[
        for (final id in ids) Variable<String>(id),
      ],
    ).get();

    final workoutById = <String, ({DateTime startedAt, bool deleted})>{};
    final linkByWorkoutId = <String, ({String id, String templateId})>{};
    final workoutIdsByExerciseId = <String, Set<String>>{};
    for (final row in workoutRows) {
      final fields = (row.data['memory_workout']! as String).split('\u001f');
      final workoutId = fields[_MemoryWorkoutRow.workoutId];
      workoutById[workoutId] ??= (
        // Drift stores a DateTime as whole seconds since the epoch.
        startedAt: DateTime.fromMillisecondsSinceEpoch(
          int.parse(fields[_MemoryWorkoutRow.workoutStartedAt]) * 1000,
          isUtc: true,
        ),
        deleted: fields[_MemoryWorkoutRow.workoutDeleted].isNotEmpty,
      );
      // A Workout has at most one active Template Link; should a sync race
      // ever leave two, the smallest link id decides, so the choice never
      // depends on row order.
      final linkId = fields[_MemoryWorkoutRow.linkId];
      final knownLink = linkByWorkoutId[workoutId];
      if (linkId.isNotEmpty &&
          (knownLink == null || linkId.compareTo(knownLink.id) < 0)) {
        linkByWorkoutId[workoutId] = (
          id: linkId,
          templateId: fields[_MemoryWorkoutRow.workoutTemplateId],
        );
      }
      (workoutIdsByExerciseId[fields[_MemoryWorkoutRow.exerciseId]] ??=
              <String>{})
          .add(workoutId);
    }

    final candidateWorkoutById = <String, MemoryCandidateWorkout>{
      for (final MapEntry(key: id, value: workout) in workoutById.entries)
        id: MemoryCandidateWorkout(
          id: id,
          startedAt: workout.startedAt,
          deleted: workout.deleted,
          workoutTemplateId: linkByWorkoutId[id]?.templateId,
        ),
    };
    final candidateWorkouts =
        candidateWorkoutById.values.toList(growable: false);

    // Step 2: each exercise's Sets, Workout by Workout in read order.
    final readOrderByExerciseId = <String, List<String>>{
      for (final exerciseId in ids)
        if (dimensionsByExerciseId.containsKey(exerciseId) &&
            workoutIdsByExerciseId.containsKey(exerciseId))
          exerciseId: _memoryReadOrder(
            current,
            [
              for (final workoutId in workoutIdsByExerciseId[exerciseId]!)
                candidateWorkoutById[workoutId]!,
            ],
          ),
    };
    final readCountByExerciseId = <String, int>{
      for (final exerciseId in readOrderByExerciseId.keys) exerciseId: 0,
    };
    final setsByExerciseId = <String, List<MemoryCandidateSet>>{
      for (final exerciseId in readOrderByExerciseId.keys)
        exerciseId: <MemoryCandidateSet>[],
    };
    // Long histories repeat the same few values; parse each distinct one once.
    final valuesByKey = <String, LoggedSet>{};
    final result = <String, RememberedSets>{
      for (final exerciseId in ids) exerciseId: RememberedSets.none,
    };
    final pending = readOrderByExerciseId.keys.toSet();
    var batchSize = _memoryFirstReadBatch;
    while (pending.isNotEmpty) {
      final requested = <String>{};
      final requestedWorkoutIds = <String>{};
      for (final exerciseId in pending) {
        final order = readOrderByExerciseId[exerciseId]!;
        final start = readCountByExerciseId[exerciseId]!;
        final end = math.min(start + batchSize, order.length);
        for (final workoutId in order.sublist(start, end)) {
          requested.add('$exerciseId\u001f$workoutId');
          requestedWorkoutIds.add(workoutId);
        }
        readCountByExerciseId[exerciseId] = end;
      }
      await _readMemorySets(
        exerciseIds: pending,
        workoutIds: requestedWorkoutIds,
        // Only the requested pairs: a Set of another exercise's batch read
        // out of order would let an older Workout answer early.
        accept: requested.contains,
        setsByExerciseId: setsByExerciseId,
        valuesByKey: valuesByKey,
      );
      for (final exerciseId in pending.toList(growable: false)) {
        final remembered = rememberSets(
          current: current,
          dimensions: dimensionsByExerciseId[exerciseId]!,
          workouts: candidateWorkouts,
          sets: setsByExerciseId[exerciseId]!,
        );
        if (remembered.tier != MemoryTier.none ||
            readCountByExerciseId[exerciseId] ==
                readOrderByExerciseId[exerciseId]!.length) {
          result[exerciseId] = remembered;
          pending.remove(exerciseId);
        }
      }
      batchSize *= 2;
    }

    if (kDebugMode) {
      for (final MapEntry(key: exerciseId, value: remembered)
          in result.entries) {
        debugPrint(
          'Exercise Memory: $exerciseId tier=${remembered.tier.name} '
          'source=${remembered.sourceWorkoutId}',
        );
      }
    }
    return result;
  }

  /// Reads the Sets of [exerciseIds] in [workoutIds] that are not deleted
  /// and are completed, and adds those of each pair [accept] takes to
  /// [setsByExerciseId].
  ///
  /// One row per exercise and Workout, its Sets packed into one text column
  /// with group_concat (_MemorySetsRow): the cost is per row read across
  /// FFI, not the query. group_concat's order is undefined, which is fine
  /// because [rememberSets] orders the Sets. The WHERE clause fixes every
  /// Set's deleted and completed state, so those are not read back.
  Future<void> _readMemorySets({
    required Set<String> exerciseIds,
    required Set<String> workoutIds,
    required bool Function(String pair) accept,
    required Map<String, List<MemoryCandidateSet>> setsByExerciseId,
    required Map<String, LoggedSet> valuesByKey,
  }) async {
    final exercisePlaceholders =
        List<String>.filled(exerciseIds.length, '?').join(', ');
    final allWorkoutIds = workoutIds.toList(growable: false);
    // Bound the bound variables of one statement.
    for (var start = 0;
        start < allWorkoutIds.length;
        start += _memoryWorkoutIdsPerQuery) {
      final chunk = allWorkoutIds.sublist(
        start,
        math.min(start + _memoryWorkoutIdsPerQuery, allWorkoutIds.length),
      );
      final workoutPlaceholders =
          List<String>.filled(chunk.length, '?').join(', ');
      final rows = await _database.customSelect(
        'SELECT s.exercise_id || char(31) || s.workout_id || char(31) || '
        // printf renders a NULL %s as an empty string, and builds each Set's
        // text in one step, which is cheaper than a chain of ||.
        'group_concat(printf('
        "'%s\u001e%d\u001e%s\u001e%s\u001e%s\u001e%s\u001e%s\u001e%s"
        "\u001e%s\u001e%s', "
        's.id, s.position, s.load_entered, s.load_unit, '
        's.reps_entered, s.reps_unit, s.duration_entered, s.duration_unit, '
        's.distance_entered, s.distance_unit), char(29)) AS memory_sets '
        'FROM logged_sets s '
        'WHERE s.workout_id IN ($workoutPlaceholders) '
        'AND s.exercise_id IN ($exercisePlaceholders) '
        'AND s.deleted_at IS NULL AND s.is_completed = 1 '
        'GROUP BY s.exercise_id, s.workout_id',
        variables: <Variable<Object>>[
          for (final id in chunk) Variable<String>(id),
          for (final id in exerciseIds) Variable<String>(id),
        ],
      ).get();
      for (final row in rows) {
        final fields = (row.data['memory_sets']! as String).split('\u001f');
        final exerciseId = fields[_MemorySetsRow.exerciseId];
        final workoutId = fields[_MemorySetsRow.workoutId];
        if (!accept('$exerciseId\u001f$workoutId')) {
          continue;
        }
        final candidates = setsByExerciseId[exerciseId]!;
        for (final packedSet in fields[_MemorySetsRow.sets].split('\u001d')) {
          final idEnd = packedSet.indexOf('\u001e');
          final positionEnd = packedSet.indexOf('\u001e', idEnd + 1);
          final valuesKey = packedSet.substring(positionEnd + 1);
          candidates.add(MemoryCandidateSet(
            id: packedSet.substring(0, idEnd),
            workoutId: workoutId,
            position: int.parse(packedSet.substring(idEnd + 1, positionEnd)),
            deleted: false,
            completed: true,
            values: valuesByKey[valuesKey] ??= _memoryValuesFromPacked(
              valuesKey,
            ),
          ));
        }
      }
    }
  }

  /// The Last Session of each of [exerciseIds] for the existing Workout
  /// [workoutId]: [rememberSetsFor] with `current` built from the Workout's
  /// `startedAt` and its active Template Link.
  ///
  /// Should a sync race ever leave two active Template Links on one Workout,
  /// the smallest link id decides, as in [rememberSetsFor].
  Future<Map<String, RememberedSets>> rememberSetsForWorkout(
    String workoutId,
    Iterable<String> exerciseIds,
  ) async {
    final workout = await (_database.select(_database.workoutSessions)
          ..where((row) => row.id.equals(workoutId)))
        .getSingleOrNull();
    if (workout == null) {
      throw StateError('Workout session not found: $workoutId.');
    }
    final links = await (_database.select(_database.templateLinks)
          ..where(
            (row) => row.deletedAt.isNull() & row.workoutId.equals(workoutId),
          ))
        .get();
    // Compared in Dart, by code unit, as [rememberSetsFor] and the server
    // do, not by SQL collation.
    final link = links.isEmpty
        ? null
        : links.reduce((a, b) => b.id.compareTo(a.id) < 0 ? b : a);
    return rememberSetsFor(
      current: MemoryWorkoutRef(
        id: workoutId,
        startedAt: workout.startedAt,
        workoutTemplateId: link?.workoutTemplateId,
      ),
      exerciseIds: exerciseIds,
    );
  }

  /// The values and rest the first Set of [exerciseId] in [workoutId] takes
  /// when the exercise has no Sets there yet: Set Ordinal 1 of
  /// [plannedValuesFor] over one block with no targets, from the
  /// exercise's Last Session (docs/designs/exercise-memory.md, Technical
  /// Plan section 3).
  ///
  /// With no Last Session, load is absent and every other dimension is the
  /// `"0"` placeholder. Null only when the exercise is not in the catalog.
  /// The Training Screen reads this once, when the exercise opens, never on
  /// Log set. [rememberSetsFor] logs the tier and source Workout id (never
  /// values) in debug builds.
  Future<PlannedSetValues?> resolveFirstSetValues(
    String workoutId,
    String exerciseId,
  ) async {
    final exercise = await _repositories.exercises.getById(exerciseId);
    if (exercise == null) {
      return null;
    }
    final memory = (await rememberSetsForWorkout(
          workoutId,
          <String>[exerciseId],
        ))[exerciseId] ??
        RememberedSets.none;
    return plannedValuesFor(
      blocks: const <PlannedBlock>[
        PlannedBlock(targets: null, repeat: 1, restAfter: null),
      ],
      dimensions: exercise.type.dimensions,
      memory: memory,
    ).single;
  }

  Stream<List<LoggedSetRecord>> watchActiveForWorkout(String workoutId) {
    return _activeLoggedSetQuery(workoutId: workoutId).watch().map(
          (rows) => rows.map(_loggedSetFromRow).toList(growable: false),
        );
  }

  Stream<List<LoggedSetRecord>> watchActiveForWorkoutIds(
    Set<String> workoutIds,
  ) {
    if (workoutIds.isEmpty) {
      return Stream<List<LoggedSetRecord>>.value(
        const <LoggedSetRecord>[],
      );
    }

    return _activeLoggedSetQuery(workoutIds: workoutIds).watch().map(
          (rows) => rows.map(_loggedSetFromRow).toList(growable: false),
        );
  }

  Stream<List<LoggedSetRecord>> watchAllActive() {
    return _activeLoggedSetQuery().watch().map(
          (rows) => rows.map(_loggedSetFromRow).toList(growable: false),
        );
  }

  SimpleSelectStatement<$LoggedSetsTable, LoggedSetRow> _activeLoggedSetQuery({
    String? workoutId,
    Set<String>? workoutIds,
    String? exerciseId,
  }) {
    final query = _database.select(_database.loggedSets)
      ..where((row) => row.deletedAt.isNull());
    if (workoutId != null) {
      query.where((row) => row.workoutId.equals(workoutId));
      // `id` breaks position ties (Materialize numbers each exercise from 0,
      // and Agents supply their own), so every reader of one Workout's Sets
      // gets the order the plan logging rules use (`compareSetsInPlanOrder`)
      // and two reads never disagree.
      query.orderBy([
        (row) => OrderingTerm.asc(row.position),
        (row) => OrderingTerm.asc(row.id),
      ]);
    } else if (workoutIds != null) {
      query.where((row) => row.workoutId.isIn(workoutIds));
      query.orderBy([
        (row) => OrderingTerm.asc(row.workoutId),
        (row) => OrderingTerm.asc(row.position),
        (row) => OrderingTerm.asc(row.updatedAt),
      ]);
    } else if (exerciseId != null) {
      query.where((row) => row.exerciseId.equals(exerciseId));
      query.orderBy([
        (row) => OrderingTerm.asc(row.workoutId),
        (row) => OrderingTerm.asc(row.position),
        (row) => OrderingTerm.asc(row.updatedAt),
      ]);
    } else {
      query.orderBy([
        (row) => OrderingTerm.asc(row.workoutId),
        (row) => OrderingTerm.asc(row.position),
        (row) => OrderingTerm.asc(row.updatedAt),
      ]);
    }
    return query;
  }

  Future<String> _create(LoggedSetDraft draft, WriteContext context) async {
    final workoutId = draft.workoutId;
    if (workoutId == null) {
      throw ArgumentError.value(
        draft,
        'draft',
        'Logged set creation requires a workout id.',
      );
    }
    final validation = await _validateDraft(draft);
    validation.throwIfRejected();

    final id = _repositories._ids.create(context.timestamp);
    final columns = _setColumns(draft.values);
    await _database.into(_database.loggedSets).insert(
          _loggedSetInsertCompanion(
            id: id,
            workoutId: workoutId,
            exerciseId: draft.exerciseId,
            position: draft.position,
            isCompleted: draft.isCompleted,
            columns: columns,
            plannedRestAfter: draft.plannedRestAfter,
            performedAt: draft.performedAt ?? context.timestamp,
            comment: _normalizeOptionalText(draft.comment),
            side: draft.side,
            rpe: draft.rpe,
            updatedAt: context.timestamp,
          ),
        );

    final after = await _requireRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.loggedSetsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _loggedSetImage(after),
    );

    return id;
  }

  Future<SetValidationResult> _validateDraft(LoggedSetDraft draft) {
    return _validateValuesForExercise(
      exerciseId: draft.exerciseId,
      values: draft.values.values.values,
      rpe: draft.rpe,
      side: draft.side?.name,
    );
  }

  Future<SetValidationResult> _validateValuesForExercise({
    required String exerciseId,
    required Iterable<SetDimensionValue> values,
    required Object? rpe,
    required String? side,
  }) async {
    final exerciseRow = await (_database.select(_database.exercises)
          ..where((row) => row.id.equals(exerciseId)))
        .getSingleOrNull();
    if (exerciseRow == null) {
      throw StateError('Exercise not found: $exerciseId.');
    }
    final exercise = _exerciseFromRow(exerciseRow);

    return validateSetValues(
      type: exercise.type,
      loadMode: exercise.loadMode,
      values: values,
      rpe: rpe,
      side: side,
    );
  }

  Future<void> _writePositions(
    List<LoggedSetRow> rows,
    List<int> positions,
    WriteContext context,
  ) async {
    for (var index = 0; index < rows.length; index += 1) {
      final row = rows[index];
      final position = positions[index];
      if (row.position == position) {
        continue;
      }

      await (_database.update(_database.loggedSets)
            ..where((table) => table.id.equals(row.id)))
          .write(
        LoggedSetsCompanion(
          position: Value<int>(position),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireRow(row.id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.loggedSetsTable,
        entityId: row.id,
        beforeImage: _loggedSetImage(row),
        afterImage: _loggedSetImage(after),
      );
    }
  }

  Future<LoggedSetRow> _requireRow(String id) async {
    final row = await (_database.select(_database.loggedSets)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Logged set not found: $id.');
    }
    return row;
  }
}

/// Whether [row] is a live default measurement (Body Weight or Body Fat) of
/// the kind restore and sync merge across installs by name and unit: active,
/// scalar, body composition, curated (it has a goal), and named exactly like
/// a default.
bool _isActiveDefaultMeasurementRow(MetricRow row) {
  return row.deletedAt == null &&
      row.valueShape == MetricValueShape.scalar.name &&
      row.metricGroup == MetricGroup.bodyComposition.name &&
      row.goalType != null &&
      MeasurementRepository.defaultMeasurementNames.contains(row.name);
}

/// Returns the JSON Activity Log image [encoded] with the id under [idKey]
/// mapped through [ids], or [encoded] itself when it names none of them.
String? _repointActivityImage(
  String? encoded,
  String idKey,
  Map<String, String> ids,
) {
  if (encoded == null) {
    return null;
  }
  final image = _decodeJsonObject(encoded);
  final id = image[idKey];
  if (id is! String || !ids.containsKey(id)) {
    return encoded;
  }
  return jsonEncode(<String, Object?>{...image, idKey: ids[id]});
}

class MeasurementRepository {
  const MeasurementRepository._(this._repositories);

  static const defaultBodyWeightName = 'Body Weight';
  static const defaultBodyFatName = 'Body Fat';
  static const defaultMeasurementNames = <String>{
    defaultBodyWeightName,
    defaultBodyFatName,
  };

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  /// Seeds Body Weight and Body Fat into Body Tracker when it has no
  /// measurement of that name. The ids are random, unlike the fixed ids of
  /// the other seeded entities, so two installs' defaults are different
  /// rows; backup restore and sync merge them by name and unit instead (see
  /// `PortableArchiveRepository._adoptLocalDefaultMeasurementIds` and
  /// [adoptSyncedDefaultMeasurement]).
  ///
  /// Body Tracker shows pinned measurements, so "has one" means an active,
  /// pinned measurement of that name. An active but unpinned one with the
  /// same name and unit is the server's copy from a canonical import (it
  /// arrives through sync unpinned and disabled, as the server's catalog
  /// defaults say), and is pinned and enabled here in place of seeding a
  /// second row, so its imported readings show in Body Tracker; the pin is
  /// a change that syncs, so every device sees it. A pinned one pulled from
  /// another device counts as having one, so a second device seeds nothing.
  /// Nothing in the app unpins a measurement, so this never overrides a
  /// user's choice. One in a different unit is left alone and the default is seeded next to
  /// it: a reading's value is stored in its measurement's unit.
  Future<void> ensureDefaultMeasurements({
    required MeasurementUnit bodyWeightUnit,
    String actor = 'app',
  }) async {
    final context = _repositories._writeContexts.create(actor: actor);

    await _database.transaction(() async {
      final existing = await _manageableMeasurementQuery().get();
      final defaults = <MeasurementDraft>[
        MeasurementDraft(
          name: defaultBodyWeightName,
          unit: bodyWeightUnit,
          goalType: MeasurementGoalType.decrease,
          enabled: true,
          sortOrder: 0,
        ),
        const MeasurementDraft(
          name: defaultBodyFatName,
          unit: MeasurementUnit.percent,
          goalType: MeasurementGoalType.decrease,
          enabled: true,
          sortOrder: 1,
        ),
      ];

      for (final draft in defaults) {
        if (existing.any((row) => row.name == draft.name && row.pinned)) {
          continue;
        }
        final synced = existing
            .where(
              (row) => row.name == draft.name && row.unit == draft.unit.name,
            )
            .firstOrNull;
        if (synced == null) {
          await _createMeasurementMetric(draft, context);
          continue;
        }
        await (_database.update(_database.metrics)
              ..where((row) => row.id.equals(synced.id)))
            .write(
          MetricsCompanion(
            enabled: const Value<bool>(true),
            pinned: const Value<bool>(true),
            sortOrder: Value<int>(draft.sortOrder!),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.metricsTable,
          entityId: synced.id,
          beforeImage: _metricImage(synced),
          afterImage: _metricImage(await _requireMeasurementRow(synced.id)),
        );
      }
    });
  }

  /// Folds this device's own default measurement into the server's copy of
  /// it, just pulled by sync as [syncedMetricId], so the device ends with one
  /// Body Weight (or Body Fat) holding both histories instead of two.
  ///
  /// How the duplicate arises: every install seeds Body Weight and Body Fat
  /// through [ensureDefaultMeasurements] under a fresh random id, so the
  /// server's Body Weight (from another device, or one canonical import
  /// created for a Garmin weigh-in, under a stable per-user id) never has
  /// this device's id. When this device pushes its copy, the server folds it
  /// into the existing one by name and unit and stores no row under its id
  /// (`pushMetricsInTransaction` in the server's sync.ts; the response lists
  /// it as `merged`). A copy pushed before the server had one of its own is
  /// stored as itself and never needs this.
  ///
  /// Why the device gives up its id rather than the server's: the server's
  /// id is the one every device, agent, and later import refers to, so it
  /// has to survive. The device's id is in no server row: the server
  /// aliased it to the survivor, so the readings and edits this device
  /// pushed under it already sit on the survivor there. (The restore merge
  /// keeps the local id for the opposite reason: both of its copies are
  /// device ids, and the local one may already be on the server.)
  ///
  /// The identity rule matches the restore merge and the server: an active
  /// curated measurement named exactly like a default, same name, same
  /// unit. Units must agree because a reading's value is stored in its
  /// measurement's unit; a pound Body Weight never folds into a kilogram
  /// one, and both stay. Only copies the server holds no row for fold in:
  /// `syncPreviouslySynced` false, which the push acknowledgement leaves
  /// false for a `merged` row. Two rows that both live on the server are
  /// the server's to reconcile; if each device folded its own into the
  /// other's, both would end up archived.
  ///
  /// What the merged row keeps: the server's id, and the device copy's
  /// Body Tracker settings (pinned, enabled, order, goal), with a fresh
  /// `updatedAt`, as a change this device pushes. A canonical-import copy
  /// carries the catalog's defaults (unpinned, disabled), and taking those
  /// by LWW would drop Body Weight out of Body Tracker; pushing the
  /// device's settings puts them on the server, so a later server-side edit
  /// of the row (an agent setting a goal) no longer brings `pinned=false`
  /// back. The server's version is the recoverable loser: it is the before
  /// image of the merge's Activity Log row, as sync's LWW losers always
  /// are, and no dialog asks about it.
  ///
  /// What follows the id: readings move over in place, with no change to
  /// push, because the server already stores the ones it has under the
  /// survivor; their Activity Log images are re-pointed, so the ones still
  /// pending push against the survivor and an undo from Recent activity
  /// acts on the merged measurement. Protocol target outcomes are re-pointed
  /// as new, pushable changes, so other devices stop referencing an id only
  /// this device had. The device copy itself is archived, not deleted:
  /// history survives, and any older Activity Log image that still names it
  /// keeps a row to point at. Its archive is pushed too, and the server
  /// ignores it rather than archive the survivor.
  Future<void> adoptSyncedDefaultMeasurement(
    String syncedMetricId, {
    String actor = 'sync',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final synced = await (_database.select(_database.metrics)
            ..where((row) => row.id.equals(syncedMetricId)))
          .getSingleOrNull();
      if (synced == null || !_isActiveDefaultMeasurementRow(synced)) {
        return;
      }
      final deviceCopies = await (_manageableMeasurementQuery()
            ..where(
              (row) =>
                  row.name.equals(synced.name) &
                  row.unit.equals(synced.unit) &
                  row.id.equals(synced.id).not() &
                  row.syncPreviouslySynced.equals(false),
            ))
          .get();
      if (deviceCopies.isEmpty) {
        return;
      }

      final settings = deviceCopies.first;
      await (_database.update(_database.metrics)
            ..where((row) => row.id.equals(synced.id)))
          .write(
        MetricsCompanion(
          goalType: Value<String?>(settings.goalType),
          goalTargetValue: Value<double?>(settings.goalTargetValue),
          enabled: Value<bool>(settings.enabled),
          pinned: Value<bool>(settings.pinned),
          sortOrder: Value<int>(settings.sortOrder),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.metricsTable,
        entityId: synced.id,
        beforeImage: _metricImage(synced),
        afterImage: _metricImage(await _requireMeasurementRow(synced.id)),
      );

      final syncedIdByDeviceId = <String, String>{
        for (final copy in deviceCopies) copy.id: synced.id,
      };
      final deviceIds = syncedIdByDeviceId.keys.toList(growable: false);
      await (_database.update(_database.metricReadings)
            ..where((row) => row.metricId.isIn(deviceIds)))
          .write(MetricReadingsCompanion(metricId: Value<String>(synced.id)));
      final readingActivity = await (_database.select(_database.activityLog)
            ..where(
              (row) =>
                  row.entityTable.equals(AppDatabase.metricReadingsTable) &
                  Expression.or(<Expression<bool>>[
                    for (final id in deviceIds) ...<Expression<bool>>[
                      row.beforeImage.like('%$id%'),
                      row.afterImage.like('%$id%'),
                    ],
                  ]),
            ))
          .get();
      for (final row in readingActivity) {
        final beforeImage = _repointActivityImage(
          row.beforeImage,
          'metric_id',
          syncedIdByDeviceId,
        );
        final afterImage = _repointActivityImage(
          row.afterImage,
          'metric_id',
          syncedIdByDeviceId,
        );
        if (beforeImage == row.beforeImage && afterImage == row.afterImage) {
          continue;
        }
        await (_database.update(_database.activityLog)
              ..where((activity) => activity.id.equals(row.id)))
            .write(
          ActivityLogCompanion(
            beforeImage: Value<String?>(beforeImage),
            afterImage: Value<String?>(afterImage),
          ),
        );
      }

      final outcomes = await (_database.select(_database.protocolTargetOutcomes)
            ..where((row) => row.metricId.isIn(deviceIds)))
          .get();
      for (final before in outcomes) {
        await (_database.update(_database.protocolTargetOutcomes)
              ..where((row) => row.id.equals(before.id)))
            .write(
          ProtocolTargetOutcomesCompanion(
            metricId: Value<String?>(synced.id),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await (_database.select(_database.protocolTargetOutcomes)
              ..where((row) => row.id.equals(before.id)))
            .getSingle();
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.protocolTargetOutcomesTable,
          entityId: before.id,
          beforeImage: _protocolTargetOutcomeImage(before),
          afterImage: _protocolTargetOutcomeImage(after),
        );
      }

      for (final copy in deviceCopies) {
        await _softDeleteMeasurementRow(copy, context);
      }
    });
  }

  Future<List<MeasurementRecord>> listEnabled() async {
    final rows = await _enabledMeasurementQuery().get();
    return rows.map(_measurementRecordFromMetricRow).toList(growable: false);
  }

  Future<List<MeasurementRecord>> listActive() async {
    final rows = await _manageableMeasurementQuery().get();
    return rows.map(_measurementRecordFromMetricRow).toList(growable: false);
  }

  Stream<List<MeasurementRecord>> watchCuratedActive() async* {
    List<MeasurementRecord>? lastEmitted;

    await for (final rows in _curatedMeasurementQuery().watch()) {
      final next = <MeasurementRecord>[
        for (final row in rows)
          if (_readableMeasurementRecord(row) case final measurement?)
            measurement,
      ];
      if (_sameMeasurementRecords(lastEmitted, next)) {
        continue;
      }

      lastEmitted = next;
      yield next;
    }
  }

  Stream<MeasurementRecord?> watchCuratedActiveById(String id) async* {
    final query = _curatedMeasurementQuery()..where((row) => row.id.equals(id));
    MeasurementRecord? lastEmitted;
    var hasLastEmitted = false;

    await for (final rows in query.watch()) {
      final next =
          rows.isEmpty ? null : _measurementRecordFromMetricRow(rows.single);
      if (hasLastEmitted && _sameNullableMeasurementRecord(lastEmitted, next)) {
        continue;
      }

      hasLastEmitted = true;
      lastEmitted = next;
      yield next;
    }
  }

  Stream<List<MeasurementRecord>> watchActive() async* {
    List<MeasurementRecord>? lastEmitted;

    await for (final rows in _manageableMeasurementQuery().watch()) {
      final next =
          rows.map(_measurementRecordFromMetricRow).toList(growable: false);
      if (_sameMeasurementRecords(lastEmitted, next)) {
        continue;
      }

      lastEmitted = next;
      yield next;
    }
  }

  Future<List<MeasurementTrackSummary>> listTrackSummaries() async {
    final measurements = await _enabledMeasurementQuery().get();
    final entryRowsByMeasurementId = await _latestEntryRowsByMeasurementId(
      measurements,
    );
    return _trackSummariesFromRows(measurements, entryRowsByMeasurementId);
  }

  Future<List<MeasurementHistoryEntry>> listHistoryEntries({
    String? measurementId,
  }) async {
    final measurementRows = await _curatedMeasurementQuery().get();

    final query = _activeEntryQuery();
    if (measurementId != null) {
      query.where((row) => row.metricId.equals(measurementId));
    }
    query.orderBy([
      (row) => OrderingTerm.desc(row.atTime),
      (row) => OrderingTerm.desc(row.id),
    ]);
    final rows = await query.get();

    return _measurementHistoryEntriesFromRows(measurementRows, rows);
  }

  List<MeasurementHistoryEntry> _measurementHistoryEntriesFromRows(
    List<MetricRow> measurementRows,
    List<MetricReadingRow> rows,
  ) {
    final measurementsById = <String, MeasurementRecord>{
      for (final row in measurementRows)
        if (_readableMeasurementRecord(row) case final measurement?)
          row.id: measurement,
    };

    // A Reading whose value cannot be read has no entry, and the next
    // readable one becomes its successor's predecessor.
    final readable = <MeasurementEntryRecord>[
      for (final row in rows)
        if (measurementsById.containsKey(row.metricId))
          if (_readableMeasurementEntry(row) case final entry?) entry,
    ];
    final entriesByMeasurementId = <String, List<MeasurementEntryRecord>>{};
    for (final entry in readable) {
      entriesByMeasurementId
          .putIfAbsent(entry.measurementId, () => [])
          .add(entry);
    }
    // Each measurement's entries appear in `rows` order, so a per-measurement
    // cursor finds an entry's predecessor without a search.
    final nextIndexByMeasurementId = <String, int>{};
    final history = <MeasurementHistoryEntry>[];
    for (final entry in readable) {
      final entries = entriesByMeasurementId[entry.measurementId]!;
      final index = nextIndexByMeasurementId[entry.measurementId] ?? 0;
      nextIndexByMeasurementId[entry.measurementId] = index + 1;

      history.add(
        MeasurementHistoryEntry(
          measurement: measurementsById[entry.measurementId]!,
          entry: entry,
          previousEntry: index + 1 < entries.length ? entries[index + 1] : null,
        ),
      );
    }
    return List<MeasurementHistoryEntry>.unmodifiable(history);
  }

  /// The Metric as a measurement, or null when its unit or goal type is one
  /// this build does not know. Synced rows are opaque (a newer client or an
  /// Agent may write either), so such a Metric is left out, with its
  /// Readings, instead of failing the streams Body Tracker's track list and
  /// history and Progress Overview's Body card read.
  MeasurementRecord? _readableMeasurementRecord(MetricRow row) {
    try {
      return _measurementRecordFromMetricRow(row);
    } on ArgumentError {
      return null;
    }
  }

  /// The Reading as a measurement entry, or null when its value cannot be
  /// read. Synced rows are opaque, so one malformed Reading is left out
  /// instead of failing the streams Body Tracker's track list and history
  /// and Progress Overview's Body card read.
  MeasurementEntryRecord? _readableMeasurementEntry(MetricReadingRow row) {
    try {
      return _measurementEntryRecordFromMetricReadingRow(row);
    } on StateError {
      return null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  Stream<List<MeasurementTrackSummary>> watchTrackSummaries() {
    late final StreamSubscription<List<MetricRow>> measurementSubscription;
    final entrySubscriptions =
        <String, StreamSubscription<List<MetricReadingRow>>>{};
    final entryRowsByMeasurementId = <String, List<MetricReadingRow>>{};
    final controller = StreamController<List<MeasurementTrackSummary>>();
    List<MetricRow>? latestMeasurements;
    List<String> watchedMeasurementIds = const <String>[];
    List<MeasurementTrackSummary>? lastEmitted;

    void addIfChanged(List<MeasurementTrackSummary> summaries) {
      if (_sameMeasurementTrackSummaries(lastEmitted, summaries)) {
        return;
      }
      lastEmitted = summaries;
      controller.add(summaries);
    }

    bool entriesReadyFor(List<String> measurementIds) {
      for (final measurementId in measurementIds) {
        if (!entryRowsByMeasurementId.containsKey(measurementId)) {
          return false;
        }
      }
      return true;
    }

    void emitIfReady() {
      final measurements = latestMeasurements;
      if (measurements == null || !entriesReadyFor(watchedMeasurementIds)) {
        return;
      }

      addIfChanged(
        _trackSummariesFromRows(measurements, entryRowsByMeasurementId),
      );
    }

    void watchEntriesFor(List<MetricRow> measurements) {
      final measurementIds =
          measurements.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedMeasurementIds, measurementIds)) {
        emitIfReady();
        return;
      }

      final measurementIdSet = measurementIds.toSet();
      for (final measurementId in entrySubscriptions.keys.toList()) {
        if (measurementIdSet.contains(measurementId)) {
          continue;
        }
        entrySubscriptions.remove(measurementId)?.cancel().ignore();
        entryRowsByMeasurementId.remove(measurementId);
      }

      watchedMeasurementIds = measurementIds;
      if (measurementIds.isEmpty) {
        emitIfReady();
        return;
      }

      for (final measurementId in measurementIds) {
        if (entrySubscriptions.containsKey(measurementId)) {
          continue;
        }
        entryRowsByMeasurementId.remove(measurementId);
        entrySubscriptions[measurementId] = _latestEntryRows(
          measurementId,
          limit: 2,
        ).watch().listen(
          (rows) {
            entryRowsByMeasurementId[measurementId] =
                List<MetricReadingRow>.unmodifiable(rows);
            emitIfReady();
          },
          onError: controller.addError,
        );
      }
      emitIfReady();
    }

    controller.onListen = () {
      measurementSubscription = _enabledMeasurementQuery().watch().listen(
        (rows) {
          latestMeasurements = rows;
          watchEntriesFor(rows);
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      measurementSubscription.cancel().ignore();
      for (final subscription in entrySubscriptions.values) {
        subscription.cancel().ignore();
      }
    };

    return controller.stream;
  }

  Future<Map<String, List<MetricReadingRow>>> _latestEntryRowsByMeasurementId(
    List<MetricRow> measurements,
  ) async {
    final entriesByMeasurementId = <String, List<MetricReadingRow>>{};
    for (final measurement in measurements) {
      final entries = await _latestEntryRows(measurement.id, limit: 2).get();
      entriesByMeasurementId[measurement.id] =
          List<MetricReadingRow>.unmodifiable(entries);
    }
    return Map<String, List<MetricReadingRow>>.unmodifiable(
      entriesByMeasurementId,
    );
  }

  List<MeasurementTrackSummary> _trackSummariesFromRows(
    List<MetricRow> measurements,
    Map<String, List<MetricReadingRow>> entryRowsByMeasurementId,
  ) {
    final summaries = <MeasurementTrackSummary>[];
    for (final row in measurements) {
      final measurement = _readableMeasurementRecord(row);
      if (measurement == null) {
        continue;
      }
      // Of the two latest rows read, an unreadable one is skipped, so the
      // summary may then have no previous entry.
      final entries = <MeasurementEntryRecord>[
        for (final entry
            in entryRowsByMeasurementId[row.id] ?? const <MetricReadingRow>[])
          if (_readableMeasurementEntry(entry) case final record?) record,
      ];
      summaries.add(
        MeasurementTrackSummary(
          measurement: measurement,
          latestEntry: entries.isEmpty ? null : entries.first,
          previousEntry: entries.length < 2 ? null : entries[1],
        ),
      );
    }
    return List<MeasurementTrackSummary>.unmodifiable(summaries);
  }

  Stream<List<MeasurementHistoryEntry>> watchHistoryEntries({
    String? measurementId,
  }) async* {
    if (measurementId != null) {
      yield* _watchMeasurementHistoryEntries(measurementId);
      return;
    }

    yield* _watchAllMeasurementHistoryEntries();
  }

  Stream<List<MeasurementHistoryEntry>> _watchAllMeasurementHistoryEntries() {
    late final StreamSubscription<List<MetricRow>> measurementSubscription;
    StreamSubscription<List<MetricReadingRow>>? entrySubscription;
    final controller = StreamController<List<MeasurementHistoryEntry>>();
    List<MetricRow>? latestMeasurements;
    List<MetricReadingRow>? latestEntries;
    List<String> watchedMeasurementIds = const <String>[];
    List<MeasurementHistoryEntry>? lastEmitted;

    void emitIfReady() {
      final measurements = latestMeasurements;
      final entries = latestEntries;
      if (measurements == null || entries == null) {
        return;
      }

      final history = _measurementHistoryEntriesFromRows(
        measurements,
        entries,
      );
      if (_sameMeasurementHistoryEntries(lastEmitted, history)) {
        return;
      }
      lastEmitted = history;
      controller.add(history);
    }

    void watchEntriesFor(List<MetricRow> measurements) {
      final measurementIds =
          measurements.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedMeasurementIds, measurementIds)) {
        emitIfReady();
        return;
      }

      watchedMeasurementIds = measurementIds;
      latestEntries = null;
      entrySubscription?.cancel().ignore();
      entrySubscription = null;
      if (measurementIds.isEmpty) {
        latestEntries = const <MetricReadingRow>[];
        emitIfReady();
        return;
      }

      entrySubscription =
          _activeEntryRowsForMeasurements(measurementIds).watch().listen(
        (rows) {
          latestEntries = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    }

    controller.onListen = () {
      measurementSubscription = _curatedMeasurementQuery().watch().listen(
        (rows) {
          latestMeasurements = rows;
          watchEntriesFor(rows);
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      measurementSubscription.cancel().ignore();
      entrySubscription?.cancel().ignore();
    };

    return controller.stream;
  }

  Stream<List<MeasurementHistoryEntry>> _watchMeasurementHistoryEntries(
    String measurementId,
  ) {
    late final StreamSubscription<List<MetricRow>> measurementSubscription;
    late final StreamSubscription<List<MetricReadingRow>> entrySubscription;
    final controller = StreamController<List<MeasurementHistoryEntry>>();
    List<MetricRow>? latestMeasurements;
    List<MetricReadingRow>? latestEntries;
    List<MeasurementHistoryEntry>? lastEmitted;

    void emitIfReady() {
      final measurements = latestMeasurements;
      final entries = latestEntries;
      if (measurements == null || entries == null) {
        return;
      }

      final history = _measurementHistoryEntriesFromRows(
        measurements,
        entries,
      );
      if (_sameMeasurementHistoryEntries(lastEmitted, history)) {
        return;
      }
      lastEmitted = history;
      controller.add(history);
    }

    controller.onListen = () {
      measurementSubscription = (_curatedMeasurementQuery()
            ..where((row) => row.id.equals(measurementId)))
          .watch()
          .listen(
        (rows) {
          latestMeasurements = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      entrySubscription = (_activeEntryQuery()
            ..where((row) => row.metricId.equals(measurementId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.atTime),
              (row) => OrderingTerm.desc(row.id),
            ]))
          .watch()
          .listen(
        (rows) {
          latestEntries = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      measurementSubscription.cancel().ignore();
      entrySubscription.cancel().ignore();
    };

    return controller.stream;
  }

  bool _sameMeasurementHistoryEntries(
    List<MeasurementHistoryEntry>? left,
    List<MeasurementHistoryEntry> right,
  ) {
    return _sameListBy(left, right, _sameMeasurementHistoryEntry);
  }

  bool _sameMeasurementRecords(
    List<MeasurementRecord>? left,
    List<MeasurementRecord> right,
  ) {
    return _sameListBy(left, right, _sameMeasurementRecord);
  }

  bool _sameMeasurementTrackSummaries(
    List<MeasurementTrackSummary>? left,
    List<MeasurementTrackSummary> right,
  ) {
    return _sameListBy(left, right, _sameMeasurementTrackSummary);
  }

  bool _sameMeasurementTrackSummary(
    MeasurementTrackSummary left,
    MeasurementTrackSummary right,
  ) {
    return _sameMeasurementRecord(left.measurement, right.measurement) &&
        _sameNullableMeasurementEntryRecord(
          left.latestEntry,
          right.latestEntry,
        ) &&
        _sameNullableMeasurementEntryRecord(
          left.previousEntry,
          right.previousEntry,
        );
  }

  bool _sameMeasurementHistoryEntry(
    MeasurementHistoryEntry left,
    MeasurementHistoryEntry right,
  ) {
    return _sameMeasurementRecord(left.measurement, right.measurement) &&
        _sameMeasurementEntryRecord(left.entry, right.entry) &&
        _sameNullableMeasurementEntryRecord(
          left.previousEntry,
          right.previousEntry,
        );
  }

  bool _sameMeasurementRecord(MeasurementRecord left, MeasurementRecord right) {
    return left.id == right.id &&
        left.name == right.name &&
        left.unit == right.unit &&
        left.goalType == right.goalType &&
        left.targetValue == right.targetValue &&
        left.enabled == right.enabled &&
        left.sortOrder == right.sortOrder &&
        left.updatedAt == right.updatedAt &&
        left.deletedAt == right.deletedAt;
  }

  bool _sameNullableMeasurementRecord(
    MeasurementRecord? left,
    MeasurementRecord? right,
  ) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return _sameMeasurementRecord(left, right);
  }

  bool _sameNullableMeasurementEntryRecord(
    MeasurementEntryRecord? left,
    MeasurementEntryRecord? right,
  ) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return _sameMeasurementEntryRecord(left, right);
  }

  bool _sameMeasurementEntryRecord(
    MeasurementEntryRecord left,
    MeasurementEntryRecord right,
  ) {
    return left.id == right.id &&
        left.measurementId == right.measurementId &&
        left.value == right.value &&
        left.valueEntered == right.valueEntered &&
        left.measuredAt == right.measuredAt &&
        left.provenance == right.provenance &&
        left.source == right.source &&
        left.externalId == right.externalId &&
        left.comment == right.comment &&
        left.updatedAt == right.updatedAt &&
        left.deletedAt == right.deletedAt;
  }

  Future<String> createMeasurement(
    MeasurementDraft draft, {
    String actor = 'app',
  }) async {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final activeRows = await _manageableMeasurementQuery().get();
      return _createMeasurementMetric(
        draft.copyWith(
          sortOrder: draft.sortOrder ??
              _nextPosition(activeRows, (row) => row.sortOrder),
        ),
        context,
      );
    });
  }

  Future<void> setMeasurementEnabled(
    String id,
    bool enabled, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireActiveMeasurement(id);
      if (before.enabled == enabled) {
        return;
      }

      await (_database.update(_database.metrics)
            ..where((row) => row.id.equals(id)))
          .write(
        MetricsCompanion(
          enabled: Value<bool>(enabled),
          pinned: enabled ? const Value<bool>(true) : const Value.absent(),
          updatedAt: Value<DateTime>(context.timestamp),
        ),
      );
      final after = await _requireMeasurementRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.metricsTable,
        entityId: id,
        beforeImage: _metricImage(before),
        afterImage: _metricImage(after),
      );
    });
  }

  Future<void> reorderMeasurements(
    List<String> orderedIds, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final activeRows = await _manageableMeasurementQuery().get();
      final activeById = <String, MetricRow>{
        for (final row in activeRows) row.id: row,
      };
      final nextRows = <MetricRow>[];
      for (final id in orderedIds) {
        final row = activeById.remove(id);
        if (row != null) {
          nextRows.add(row);
        }
      }
      nextRows.addAll(activeById.values);

      for (var index = 0; index < nextRows.length; index += 1) {
        final before = nextRows[index];
        if (before.sortOrder == index) {
          continue;
        }
        await (_database.update(_database.metrics)
              ..where((row) => row.id.equals(before.id)))
            .write(
          MetricsCompanion(
            sortOrder: Value<int>(index),
            updatedAt: Value<DateTime>(context.timestamp),
          ),
        );
        final after = await _requireMeasurementRow(before.id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.metricsTable,
          entityId: before.id,
          beforeImage: _metricImage(before),
          afterImage: _metricImage(after),
        );
      }
    });
  }

  Future<void> resetDefaultMeasurements({
    required MeasurementUnit bodyWeightUnit,
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final activeRows = await _manageableMeasurementQuery().get();
      final rowsByName = <String, MetricRow>{
        for (final row in activeRows) row.name: row,
      };

      await _upsertDefaultMeasurement(
        existing: rowsByName[defaultBodyWeightName],
        draft: MeasurementDraft(
          name: defaultBodyWeightName,
          unit: bodyWeightUnit,
          goalType: MeasurementGoalType.decrease,
          enabled: true,
          sortOrder: 0,
        ),
        context: context,
      );
      await _upsertDefaultMeasurement(
        existing: rowsByName[defaultBodyFatName],
        draft: const MeasurementDraft(
          name: defaultBodyFatName,
          unit: MeasurementUnit.percent,
          goalType: MeasurementGoalType.decrease,
          enabled: true,
          sortOrder: 1,
        ),
        context: context,
      );

      for (final row in activeRows) {
        if (row.name == defaultBodyWeightName ||
            row.name == defaultBodyFatName) {
          continue;
        }
        await _softDeleteMeasurementRow(row, context);
      }
    });
  }

  Future<void> softDeleteMeasurement(
    String id, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireActiveMeasurement(id);
      await _softDeleteMeasurementRow(before, context);
    });
  }

  Future<String> createEntry(
    MeasurementEntryDraft draft, {
    String actor = 'app',
  }) async {
    final comment = _normalizeOptionalText(draft.comment);

    final measurement = await _requireActiveMeasurement(draft.measurementId);
    final validation = _validateMeasurementEntryValue(
      draft,
      measurement: measurement,
    );
    return _repositories.metrics.createManualReading(
      ManualMetricReadingDraft.scalar(
        metricId: measurement.id,
        valueEntered: validation.valueEntered,
        atTime: draft.measuredAt.toUtc(),
        source: MetricReadingProvenance.manual.name,
        comment: comment,
      ),
      actor: actor,
    );
  }

  Future<void> updateEntry(
    String id,
    MeasurementEntryDraft draft, {
    String actor = 'app',
  }) async {
    final comment = _normalizeOptionalText(draft.comment);
    final measurement = await _requireActiveMeasurement(draft.measurementId);
    final validation = _validateMeasurementEntryValue(
      draft,
      measurement: measurement,
    );

    return _repositories.metrics.updateReading(
      id,
      MetricReadingUpdateDraft.scalar(
        metricId: draft.measurementId,
        valueEntered: validation.valueEntered,
        atTime: draft.measuredAt.toUtc(),
        comment: comment,
      ),
      actor: actor,
    );
  }

  Future<void> softDeleteEntry(
    String id, {
    String actor = 'app',
  }) {
    return _repositories.metrics.softDeleteReading(id, actor: actor);
  }

  Future<MeasurementValueValidation> validateEntry(
    MeasurementEntryDraft draft,
  ) async {
    final measurement = await _requireActiveMeasurement(draft.measurementId);
    return _validateMeasurementEntryValue(draft, measurement: measurement);
  }

  Future<String> _createMeasurementMetric(
    MeasurementDraft draft,
    WriteContext context,
  ) async {
    final normalized = _normalizeMeasurementDraft(draft);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.metrics).insert(
          MetricsCompanion.insert(
            id: id,
            name: normalized.name,
            unit: normalized.unit.name,
            valueShape: MetricValueShape.scalar.name,
            metricGroup: MetricGroup.bodyComposition.name,
            goalType: Value<String?>(normalized.goalType.name),
            goalTargetValue: Value<double?>(normalized.targetValue),
            enabled: Value<bool>(normalized.enabled),
            pinned: const Value<bool>(true),
            sortOrder: normalized.sortOrder!,
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireMeasurementRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _metricImage(after),
    );
    return id;
  }

  Future<void> _upsertDefaultMeasurement({
    required MetricRow? existing,
    required MeasurementDraft draft,
    required WriteContext context,
  }) async {
    if (existing == null) {
      await _createMeasurementMetric(draft, context);
      return;
    }

    final normalized = _normalizeMeasurementDraft(draft);
    final targetValue = normalized.targetValue;
    final unchanged = existing.name == normalized.name &&
        existing.unit == normalized.unit.name &&
        existing.valueShape == MetricValueShape.scalar.name &&
        existing.metricGroup == MetricGroup.bodyComposition.name &&
        existing.goalType == normalized.goalType.name &&
        existing.goalTargetValue == targetValue &&
        existing.enabled == normalized.enabled &&
        existing.pinned &&
        existing.sortOrder == normalized.sortOrder;
    if (unchanged) {
      return;
    }

    await (_database.update(_database.metrics)
          ..where((row) => row.id.equals(existing.id)))
        .write(
      MetricsCompanion(
        name: Value<String>(normalized.name),
        unit: Value<String>(normalized.unit.name),
        valueShape: Value<String>(MetricValueShape.scalar.name),
        metricGroup: Value<String>(MetricGroup.bodyComposition.name),
        goalType: Value<String?>(normalized.goalType.name),
        goalTargetValue: Value<double?>(targetValue),
        enabled: Value<bool>(normalized.enabled),
        pinned: const Value<bool>(true),
        sortOrder: Value<int>(normalized.sortOrder!),
        updatedAt: Value<DateTime>(context.timestamp),
      ),
    );
    final after = await _requireMeasurementRow(existing.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricsTable,
      entityId: existing.id,
      beforeImage: _metricImage(existing),
      afterImage: _metricImage(after),
    );
  }

  Future<void> _softDeleteMeasurementRow(
    MetricRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.metrics)
          ..where((row) => row.id.equals(before.id)))
        .write(
      MetricsCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _requireMeasurementRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricsTable,
      entityId: before.id,
      beforeImage: _metricImage(before),
      afterImage: _metricImage(after),
    );
  }

  Future<MetricRow> _requireActiveMeasurement(String id) async {
    final query = _manageableMeasurementQuery()
      ..where((row) => row.id.equals(id));
    final row = await query.getSingleOrNull();
    if (row == null) {
      throw StateError('Measurement not found: $id.');
    }
    return row;
  }

  Future<MetricRow> _requireMeasurementRow(String id) async {
    final row = await (_database.select(_database.metrics)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Measurement not found: $id.');
    }
    return row;
  }

  SimpleSelectStatement<$MetricsTable, MetricRow>
      _manageableMeasurementQuery() {
    return _database.select(_database.metrics)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.valueShape.equals(MetricValueShape.scalar.name) &
            row.metricGroup.equals(MetricGroup.bodyComposition.name) &
            row.goalType.isNotNull(),
      )
      ..orderBy([
        (row) => OrderingTerm.asc(row.sortOrder),
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  SimpleSelectStatement<$MetricsTable, MetricRow> _curatedMeasurementQuery() {
    return _manageableMeasurementQuery()
      ..where((row) => row.pinned.equals(true));
  }

  SimpleSelectStatement<$MetricsTable, MetricRow> _enabledMeasurementQuery() {
    return _curatedMeasurementQuery()..where((row) => row.enabled.equals(true));
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _activeEntryQuery() {
    return _database.select(_database.metricReadings)
      ..where((row) => row.deletedAt.isNull());
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _latestEntryRows(String measurementId, {required int limit}) {
    return _database.select(_database.metricReadings)
      ..where(
        (row) => row.deletedAt.isNull() & row.metricId.equals(measurementId),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.atTime),
        (row) => OrderingTerm.desc(row.id),
      ])
      ..limit(limit);
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _activeEntryRowsForMeasurements(List<String> measurementIds) {
    return _database.select(_database.metricReadings)
      ..where(
        (row) => row.deletedAt.isNull() & row.metricId.isIn(measurementIds),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.atTime),
        (row) => OrderingTerm.desc(row.id),
      ]);
  }

  MeasurementValueValidation _validateMeasurementEntryValue(
    MeasurementEntryDraft draft, {
    required MetricRow measurement,
  }) {
    return validateMeasurementValue(
      entered: draft.valueEntered,
      unit: measurement.unit,
    );
  }

  MeasurementDraft _normalizeMeasurementDraft(MeasurementDraft draft) {
    final name = draft.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(draft.name, 'name', 'Name is required.');
    }

    final targetValue = validateMeasurementTargetValue(
      goalType: draft.goalType.name,
      targetValue: draft.targetValue,
    );

    return MeasurementDraft(
      name: name,
      unit: draft.unit,
      goalType: draft.goalType,
      targetValue: targetValue,
      enabled: draft.enabled,
      sortOrder: draft.sortOrder,
    );
  }

  MeasurementRecord _measurementRecordFromMetricRow(MetricRow row) {
    return MeasurementRecord(
      id: row.id,
      name: row.name,
      unit: MeasurementUnit.values.byName(row.unit),
      goalType: MeasurementGoalType.values.byName(row.goalType!),
      targetValue: row.goalTargetValue,
      enabled: row.enabled,
      sortOrder: row.sortOrder,
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
    );
  }

  MeasurementEntryRecord _measurementEntryRecordFromMetricReadingRow(
    MetricReadingRow row,
  ) {
    return MeasurementEntryRecord(
      id: row.id,
      measurementId: row.metricId,
      value: _metricReadingScalarValue(row),
      valueEntered: _metricReadingScalarEntered(row),
      measuredAt: (row.atTime ?? row.windowStartedAt ?? row.updatedAt).toUtc(),
      provenance: MetricReadingProvenance.values.byName(row.provenance),
      source: row.source,
      externalId: row.externalId,
      comment: row.comment,
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
    );
  }

  double _metricReadingScalarValue(MetricReadingRow row) {
    final scalarValue = row.scalarValue;
    if (scalarValue != null) {
      return scalarValue;
    }
    final decoded = jsonDecode(row.valueJson);
    if (decoded is Map<String, Object?> && decoded['value'] is num) {
      return (decoded['value']! as num).toDouble();
    }
    throw StateError('Metric Reading ${row.id} does not have a scalar value.');
  }

  String _metricReadingScalarEntered(MetricReadingRow row) {
    final scalarEntered = row.scalarEntered;
    if (scalarEntered != null) {
      return scalarEntered;
    }
    final decoded = jsonDecode(row.valueJson);
    if (decoded is Map<String, Object?> && decoded['entered'] is String) {
      return decoded['entered']! as String;
    }
    return _formatMetricReadingScalar(_metricReadingScalarValue(row));
  }

  String _formatMetricReadingScalar(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    var result = value.toString();
    while (result.contains('.') && result.endsWith('0')) {
      result = result.substring(0, result.length - 1);
    }
    if (result.endsWith('.')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}

class MetricRepository {
  const MetricRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<List<MetricRecord>> listActive() async {
    final rows = await _activeMetricQuery().get();
    return rows.map(_metricRecordFromRow).toList(growable: false);
  }

  /// Lists active `Metric` outcome options for picker paths that only need an
  /// id and label. Full `MetricRecord`s remain available to series and detail
  /// reads that need units, groups, goals, or lifecycle metadata.
  Future<List<MetricOptionRecord>> listMetricOptions() async {
    final rows = await _activeMetricQuery().get();
    return _metricOptionsFromRows(rows);
  }

  /// Reactive variant of [listMetricOptions]. It emits only when the visible
  /// option set changes, so unit/goal/enabled edits do not rebuild outcome
  /// pickers that only render Metric identity.
  Stream<List<MetricOptionRecord>> watchMetricOptions() {
    return _activeMetricQuery()
        .watch()
        .map(_metricOptionsFromRows)
        .distinct(_sameMetricOptionRecords);
  }

  Future<List<MetricRecord>> listEnabled() async {
    final rows = await (_database.select(_database.metrics)
          ..where((row) => row.deletedAt.isNull() & row.enabled.equals(true))
          ..orderBy([
            (row) => OrderingTerm.desc(row.pinned),
            (row) => OrderingTerm.asc(row.sortOrder),
            (row) => OrderingTerm.asc(row.name),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
    return rows.map(_metricRecordFromRow).toList(growable: false);
  }

  Future<String> createMetric(
    MetricDraft draft, {
    String actor = 'app',
  }) async {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final activeRows = await _activeMetricQuery().get();
      return _createMetric(
        draft.copyWith(
          sortOrder: draft.sortOrder ??
              _nextPosition(activeRows, (row) => row.sortOrder),
        ),
        context,
      );
    });
  }

  Future<List<MetricReadingRecord>> listReadings(String metricId) async {
    final rows = await (_database.select(_database.metricReadings)
          ..where(
            (row) => row.deletedAt.isNull() & row.metricId.equals(metricId),
          )
          ..orderBy([
            (row) => OrderingTerm.desc(row.atTime),
            (row) => OrderingTerm.desc(row.windowStartedAt),
            (row) => OrderingTerm.desc(row.id),
          ]))
        .get();
    return rows.map(_metricReadingRecordFromRow).toList(growable: false);
  }

  /// The first enabled `Metric` whose name matches [name], or `null`.
  ///
  /// A read-only lookup used by the trends surface to resolve a `Metric` series
  /// family (e.g. calories burned) to read alongside the derived nutrition
  /// analytics. The two families stay distinct stores: this only reads the
  /// Metric domain (NUTRITION.md §2, "join, never merge").
  Future<MetricRecord?> findEnabledMetricByName(String name) async {
    final row = await (_database.select(_database.metrics)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.enabled.equals(true) &
                row.name.equals(name),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.sortOrder),
            (row) => OrderingTerm.asc(row.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _metricRecordFromRow(row);
  }

  /// A read-only `Metric` series: the metric and its active `Reading`s,
  /// optionally scoped to the `[from, to]` window. Returns `null` when the
  /// metric is unknown.
  ///
  /// This is a pure read off the Metric store — the stored, provenance-stamped
  /// signals. It performs no writes and exposes no recalculate path;
  /// the trends surface joins it with the derived nutrition analytics only at
  /// display time, never merging the two into a shared series table.
  Future<MetricSeriesData?> metricSeries(
    String metricId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final metricRow = await (_database.select(_database.metrics)
          ..where((row) => row.id.equals(metricId) & row.deletedAt.isNull()))
        .getSingleOrNull();
    if (metricRow == null) {
      return null;
    }
    final readings = await _metricSeriesReadingRows(
      metricId,
      from: from,
      to: to,
    ).get();
    return MetricSeriesData(
      metric: _metricRecordFromRow(metricRow),
      readings:
          readings.map(_metricReadingRecordFromRow).toList(growable: false),
    );
  }

  /// Reactive [metricSeries] — re-emits when the metric or its Readings change.
  Stream<MetricSeriesData?> watchMetricSeries(
    String metricId, {
    DateTime? from,
    DateTime? to,
  }) {
    late final StreamSubscription<List<MetricRow>> metricSubscription;
    late final StreamSubscription<List<MetricReadingRow>> readingSubscription;
    final controller = StreamController<MetricSeriesData?>();
    List<MetricRow>? latestMetrics;
    List<MetricReadingRow>? latestReadings;
    MetricSeriesData? lastEmitted;
    var emittedNull = false;

    void addIfChanged(MetricSeriesData? series) {
      if (series == null) {
        if (emittedNull && lastEmitted == null) {
          return;
        }
        emittedNull = true;
        lastEmitted = null;
        controller.add(null);
        return;
      }

      if (_sameMetricSeriesData(lastEmitted, series)) {
        return;
      }
      emittedNull = false;
      lastEmitted = series;
      controller.add(series);
    }

    void emitIfReady() {
      final metrics = latestMetrics;
      final readings = latestReadings;
      if (metrics == null || readings == null) {
        return;
      }
      if (metrics.isEmpty) {
        addIfChanged(null);
        return;
      }

      addIfChanged(
        MetricSeriesData(
          metric: _metricRecordFromRow(metrics.single),
          readings:
              readings.map(_metricReadingRecordFromRow).toList(growable: false),
        ),
      );
    }

    controller.onListen = () {
      metricSubscription = (_database.select(_database.metrics)
            ..where((row) => row.id.equals(metricId) & row.deletedAt.isNull()))
          .watch()
          .listen(
        (rows) {
          latestMetrics = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
      readingSubscription = _metricSeriesReadingRows(
        metricId,
        from: from,
        to: to,
      ).watch().listen(
        (rows) {
          latestReadings = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      metricSubscription.cancel().ignore();
      readingSubscription.cancel().ignore();
    };

    return controller.stream;
  }

  /// Reactive lookup for one enabled monitoring `Metric` series by name.
  ///
  /// This is narrower than [watchEnabledMetricSeries]: callers that need one
  /// well-known tracker signal, such as calories burned for energy balance, do
  /// not subscribe to every enabled monitoring metric in the window.
  Stream<MetricSeriesData?> watchMonitoringMetricSeriesByName(
    String name, {
    DateTime? from,
    DateTime? to,
  }) {
    late final StreamSubscription<List<MetricRow>> metricSubscription;
    StreamSubscription<List<MetricReadingRow>>? readingSubscription;
    final controller = StreamController<MetricSeriesData?>();
    MetricRow? latestMetric;
    List<MetricReadingRow>? latestReadings;
    String? watchedMetricId;
    MetricSeriesData? lastEmitted;
    var emittedNull = false;

    void addIfChanged(MetricSeriesData? series) {
      if (series == null) {
        if (emittedNull && lastEmitted == null) {
          return;
        }
        emittedNull = true;
        lastEmitted = null;
        controller.add(null);
        return;
      }

      if (_sameMetricSeriesData(lastEmitted, series)) {
        return;
      }
      emittedNull = false;
      lastEmitted = series;
      controller.add(series);
    }

    void emitIfReady() {
      final metric = latestMetric;
      if (metric == null) {
        addIfChanged(null);
        return;
      }
      final readings = latestReadings;
      if (readings == null) {
        return;
      }

      addIfChanged(
        MetricSeriesData(
          metric: _metricRecordFromRow(metric),
          readings:
              readings.map(_metricReadingRecordFromRow).toList(growable: false),
        ),
      );
    }

    void watchReadingsFor(MetricRow? metric) {
      final metricId = metric?.id;
      if (watchedMetricId == metricId) {
        emitIfReady();
        return;
      }

      watchedMetricId = metricId;
      latestReadings = null;
      readingSubscription?.cancel().ignore();
      readingSubscription = null;
      if (metricId == null) {
        latestReadings = const <MetricReadingRow>[];
        emitIfReady();
        return;
      }

      readingSubscription = _metricSeriesReadingRows(
        metricId,
        from: from,
        to: to,
      ).watch().listen(
        (rows) {
          latestReadings = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    }

    controller.onListen = () {
      metricSubscription = _monitoringMetricByNameQuery(name).watch().listen(
        (rows) {
          latestMetric = rows.isEmpty ? null : rows.first;
          watchReadingsFor(latestMetric);
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      metricSubscription.cancel().ignore();
      readingSubscription?.cancel().ignore();
    };

    return controller.stream;
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _metricSeriesReadingRows(
    String metricId, {
    DateTime? from,
    DateTime? to,
  }) {
    return _enabledMetricSeriesReadingRows(
      <String>[metricId],
      from: from,
      to: to,
    );
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _enabledMetricSeriesReadingRows(
    List<String> metricIds, {
    DateTime? from,
    DateTime? to,
  }) {
    final query = _database.select(_database.metricReadings)
      ..where(
        (row) => row.deletedAt.isNull() & row.metricId.isIn(metricIds),
      );
    if (from != null) {
      query.where(
        (row) =>
            row.atTime.isBiggerOrEqualValue(from) |
            row.windowEndedAt.isBiggerOrEqualValue(from),
      );
    }
    if (to != null) {
      query.where(
        (row) =>
            row.atTime.isSmallerThanValue(to) |
            row.windowStartedAt.isSmallerThanValue(to),
      );
    }
    return query
      ..orderBy([
        (row) => OrderingTerm.asc(row.metricId),
        (row) => OrderingTerm.asc(row.atTime),
        (row) => OrderingTerm.asc(row.windowEndedAt),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  Future<List<MonitoringMetricSummary>> listMonitoringSummaries() async {
    final metricRows = await _monitoringMetricQuery().get();
    final readingRowsByMetricId = await _latestReadingRowsByMetricId(
      metricRows,
    );
    return _monitoringSummariesFromRows(metricRows, readingRowsByMetricId);
  }

  Future<List<MetricSummary>> listMetricSummaries() async {
    final metricRows = await _activeMetricQuery().get();
    final readingRowsByMetricId = await _latestReadingRowsByMetricId(
      metricRows,
    );
    return _metricSummariesFromRows(metricRows, readingRowsByMetricId);
  }

  Stream<List<MonitoringMetricSummary>> watchMonitoringSummaries() {
    return _watchMetricSummaryRows<MonitoringMetricSummary>(
      metricQuery: _monitoringMetricQuery,
      buildSummaries: _monitoringSummariesFromRows,
      sameSummaries: _sameMonitoringMetricSummaries,
    );
  }

  /// The Health Metrics explorer's Metrics. Lab Metrics are left out
  /// (docs/designs/lab-results.md, The display, "Excluded elsewhere"), which
  /// keeps them away from its name-based grouping, daily summing and Trend.
  /// Only this query filters them: other callers of [_activeMetricQuery],
  /// such as the Effect outcome picker, still list Lab Metrics.
  Stream<List<MetricSummary>> watchMetricSummaries() {
    return _watchMetricSummaryRows<MetricSummary>(
      metricQuery: () =>
          _activeMetricQuery()..where((row) => row.labTestKey.isNull()),
      buildSummaries: _metricSummariesFromRows,
      sameSummaries: _sameMetricSummaries,
    );
  }

  Future<Map<String, List<MetricReadingRow>>> _latestReadingRowsByMetricId(
    List<MetricRow> metricRows,
  ) async {
    final readingsByMetricId = <String, List<MetricReadingRow>>{};
    for (final metricRow in metricRows) {
      final readingRows = await _latestMetricReadingRows(
        metricRow.id,
        limit: 2,
      ).get();
      readingsByMetricId[metricRow.id] = List<MetricReadingRow>.unmodifiable(
        readingRows,
      );
    }
    return Map<String, List<MetricReadingRow>>.unmodifiable(
      readingsByMetricId,
    );
  }

  Stream<List<TSummary>> _watchMetricSummaryRows<TSummary>({
    required SimpleSelectStatement<$MetricsTable, MetricRow> Function()
        metricQuery,
    required List<TSummary> Function(
      List<MetricRow> metricRows,
      Map<String, List<MetricReadingRow>> readingRowsByMetricId,
    ) buildSummaries,
    required bool Function(List<TSummary>? left, List<TSummary> right)
        sameSummaries,
  }) {
    late final StreamSubscription<List<MetricRow>> metricSubscription;
    final readingSubscriptions =
        <String, StreamSubscription<List<MetricReadingRow>>>{};
    final readingRowsByMetricId = <String, List<MetricReadingRow>>{};
    final controller = StreamController<List<TSummary>>();
    List<MetricRow>? latestMetrics;
    List<String> watchedMetricIds = const <String>[];
    List<TSummary>? lastEmitted;

    void addIfChanged(List<TSummary> summaries) {
      if (sameSummaries(lastEmitted, summaries)) {
        return;
      }
      lastEmitted = summaries;
      controller.add(summaries);
    }

    bool readingsReadyFor(List<String> metricIds) {
      for (final metricId in metricIds) {
        if (!readingRowsByMetricId.containsKey(metricId)) {
          return false;
        }
      }
      return true;
    }

    void emitIfReady() {
      final metricRows = latestMetrics;
      if (metricRows == null || !readingsReadyFor(watchedMetricIds)) {
        return;
      }

      addIfChanged(buildSummaries(metricRows, readingRowsByMetricId));
    }

    void watchReadingsFor(List<MetricRow> metricRows) {
      final metricIds = metricRows.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedMetricIds, metricIds)) {
        emitIfReady();
        return;
      }

      final metricIdSet = metricIds.toSet();
      for (final metricId in readingSubscriptions.keys.toList()) {
        if (metricIdSet.contains(metricId)) {
          continue;
        }
        readingSubscriptions.remove(metricId)?.cancel().ignore();
        readingRowsByMetricId.remove(metricId);
      }

      watchedMetricIds = metricIds;
      if (metricIds.isEmpty) {
        emitIfReady();
        return;
      }

      for (final metricId in metricIds) {
        if (readingSubscriptions.containsKey(metricId)) {
          continue;
        }
        readingRowsByMetricId.remove(metricId);
        readingSubscriptions[metricId] = _latestMetricReadingRows(
          metricId,
          limit: 2,
        ).watch().listen(
          (rows) {
            readingRowsByMetricId[metricId] =
                List<MetricReadingRow>.unmodifiable(rows);
            emitIfReady();
          },
          onError: controller.addError,
        );
      }
      emitIfReady();
    }

    controller.onListen = () {
      metricSubscription = metricQuery().watch().listen(
        (rows) {
          latestMetrics = rows;
          watchReadingsFor(rows);
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      metricSubscription.cancel().ignore();
      for (final subscription in readingSubscriptions.values) {
        subscription.cancel().ignore();
      }
    };

    return controller.stream;
  }

  /// Every enabled monitoring `Metric` as a read-only series scoped to the
  /// `[from, to)` window. Read-only; the Metric family the trends surface shows
  /// alongside the derived nutrition analytics (NUTRITION.md §2).
  Future<List<MetricSeriesData>> listEnabledMetricSeries({
    DateTime? from,
    DateTime? to,
  }) async {
    final metricRows = await _monitoringMetricQuery().get();
    if (metricRows.isEmpty) {
      return const <MetricSeriesData>[];
    }
    final readingRows = await _enabledMetricSeriesReadingRows(
      metricRows.map((row) => row.id).toList(growable: false),
      from: from,
      to: to,
    ).get();
    return _metricSeriesDataListFromRows(metricRows, readingRows);
  }

  /// Reactive [listEnabledMetricSeries] — re-emits when a metric or Reading
  /// changes. Purely a read off the Metric store; no writes.
  Stream<List<MetricSeriesData>> watchEnabledMetricSeries({
    DateTime? from,
    DateTime? to,
  }) {
    late final StreamSubscription<List<MetricRow>> metricSubscription;
    StreamSubscription<List<MetricReadingRow>>? readingSubscription;
    final controller = StreamController<List<MetricSeriesData>>();
    List<MetricRow>? latestMetrics;
    List<MetricReadingRow>? latestReadings;
    List<String> watchedMetricIds = const <String>[];
    List<MetricSeriesData>? lastEmitted;

    void addIfChanged(List<MetricSeriesData> series) {
      if (_sameMetricSeriesDataList(lastEmitted, series)) {
        return;
      }
      lastEmitted = series;
      controller.add(series);
    }

    void emitIfReady() {
      final metricRows = latestMetrics;
      final readingRows = latestReadings;
      if (metricRows == null || readingRows == null) {
        return;
      }

      addIfChanged(_metricSeriesDataListFromRows(metricRows, readingRows));
    }

    void watchReadingsFor(List<MetricRow> metricRows) {
      final metricIds = metricRows.map((row) => row.id).toList(growable: false);
      if (_sameRowList(watchedMetricIds, metricIds)) {
        emitIfReady();
        return;
      }

      watchedMetricIds = metricIds;
      latestReadings = null;
      readingSubscription?.cancel().ignore();
      readingSubscription = null;
      if (metricIds.isEmpty) {
        latestReadings = const <MetricReadingRow>[];
        emitIfReady();
        return;
      }

      readingSubscription = _enabledMetricSeriesReadingRows(
        metricIds,
        from: from,
        to: to,
      ).watch().listen(
        (rows) {
          latestReadings = rows;
          emitIfReady();
        },
        onError: controller.addError,
      );
    }

    controller.onListen = () {
      metricSubscription = _monitoringMetricQuery().watch().listen(
        (rows) {
          latestMetrics = rows;
          watchReadingsFor(rows);
        },
        onError: controller.addError,
      );
    };
    controller.onCancel = () {
      metricSubscription.cancel().ignore();
      readingSubscription?.cancel().ignore();
    };

    return controller.stream;
  }

  Future<void> applySyncImage({
    required String entityTable,
    required Map<String, Object?> image,
    required String deviceId,
    required String batchId,
    String actor = 'sync',
    String? activityLogId,
    Map<String, Object?>? activityBeforeImage,
    Map<String, Object?>? activityAfterImage,
    DateTime? activityOccurredAt,
  }) {
    if (entityTable != AppDatabase.metricsTable &&
        entityTable != AppDatabase.metricReadingsTable) {
      throw ArgumentError.value(
        entityTable,
        'entityTable',
        'Unsupported metric sync entity.',
      );
    }
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );

    return _database.transaction(() async {
      final id = _activityRequiredString(image, 'id');
      final localBeforeImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );

      switch (entityTable) {
        case AppDatabase.metricsTable:
          // The stored key is read first: `lab_test_key` is write-once.
          final storedLabTestKey = await _storedMetricLabTestKey(
            _database,
            id,
          );
          await _database.into(_database.metrics).insertOnConflictUpdate(
                _metricSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                  storedLabTestKey: storedLabTestKey,
                ),
              );
        case AppDatabase.metricReadingsTable:
          await _database.into(_database.metricReadings).insertOnConflictUpdate(
                _metricReadingSyncCompanionFromImage(
                  image,
                  syncDeviceId: deviceId,
                ),
              );
      }

      final localAfterImage = await _repositories.activityLog._currentImageFor(
        entityTable: entityTable,
        entityId: id,
      );
      if (localAfterImage == null ||
          (localBeforeImage != null &&
              _activityImagesEqual(localBeforeImage, localAfterImage))) {
        return;
      }

      await _repositories._activityLogWriter.append(
        context,
        entityTable: entityTable,
        entityId: id,
        beforeImage: activityBeforeImage ?? localBeforeImage,
        afterImage: activityAfterImage ?? localAfterImage,
        id: activityLogId,
        occurredAt: activityOccurredAt,
        syncAcknowledgedAt: context.timestamp,
      );
    });
  }

  Future<String> createManualReading(
    ManualMetricReadingDraft draft, {
    String actor = 'app',
  }) async {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final metric = await _requireActiveMetric(draft.metricId);
      return _insertMetricReading(metric, draft, context);
    });
  }

  /// Normalises [draft] against [metric], inserts one manual Reading and
  /// appends its Activity Log entry under [context]. The caller owns the
  /// transaction and has checked that [metric] is live, so several Readings
  /// (a Lab Results collection) can share one Batch.
  Future<String> _insertMetricReading(
    MetricRow metric,
    ManualMetricReadingDraft draft,
    WriteContext context,
  ) async {
    final normalized = _normalizeManualReadingDraft(draft, metric: metric);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.metricReadings).insert(
          MetricReadingsCompanion.insert(
            id: id,
            metricId: metric.id,
            valueJson: normalized.valueJson,
            scalarValue: Value<double?>(normalized.scalarValue),
            scalarEntered: Value<String?>(normalized.scalarEntered),
            atTime: Value<DateTime?>(normalized.atTime),
            windowStartedAt: Value<DateTime?>(
              normalized.windowStartedAt,
            ),
            windowEndedAt: Value<DateTime?>(normalized.windowEndedAt),
            provenance: MetricReadingProvenance.manual.name,
            source: normalized.source,
            externalId: Value<String?>(normalized.externalId),
            comment: Value<String?>(normalized.comment),
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireReadingRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricReadingsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _metricReadingImage(after),
    );
    return id;
  }

  Future<void> updateReading(
    String id,
    MetricReadingUpdateDraft draft, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireActiveReadingRow(id);
      final provenance = MetricReadingProvenance.values.byName(
        before.provenance,
      );
      if (provenance == MetricReadingProvenance.integration) {
        throw StateError(
          'Integration Metric Readings are immutable; delete and add a '
          'manual Reading to override: $id.',
        );
      }
      if (before.metricId != draft.metricId) {
        throw StateError('Metric Reading cannot change Metric.');
      }
      final metric = await _requireActiveMetric(draft.metricId);
      final normalized = _normalizeMetricReadingUpdateDraft(
        draft,
        metric: metric,
      );
      await _writeMetricReadingValues(
        id,
        normalized,
        updatedAt: context.timestamp,
      );
      final after = await _requireReadingRow(id);
      await _repositories._activityLogWriter.append(
        context,
        entityTable: AppDatabase.metricReadingsTable,
        entityId: id,
        beforeImage: _metricReadingImage(before),
        afterImage: _metricReadingImage(after),
      );
    });
  }

  Future<List<String>> upsertIntegrationReadings(
    List<IntegrationMetricReadingDraft> drafts, {
    String actor = 'integration',
  }) {
    if (drafts.isEmpty) {
      return Future<List<String>>.value(const <String>[]);
    }
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final ids = <String>[];
      // A batch spans few metrics and never writes them, so look each up once.
      final metricsById = <String, MetricRow>{};
      for (final draft in drafts) {
        final metric = metricsById[draft.metricId] ??=
            await _requireActiveMetric(draft.metricId);
        final normalized = _normalizeIntegrationReadingDraft(
          draft,
          metric: metric,
        );
        final existing = await _findIntegrationReadingByImportKey(
          source: normalized.source,
          externalId: normalized.externalId!,
        );
        if (existing != null) {
          ids.add(existing.id);
          if (existing.deletedAt != null) {
            continue;
          }
          await _writeMetricReadingValues(
            existing.id,
            normalized,
            metricId: metric.id,
            provenance: MetricReadingProvenance.integration,
            source: normalized.source,
            externalId: normalized.externalId,
            updatedAt: context.timestamp,
          );
          final after = await _requireReadingRow(existing.id);
          await _repositories._activityLogWriter.append(
            context,
            entityTable: AppDatabase.metricReadingsTable,
            entityId: existing.id,
            beforeImage: _metricReadingImage(existing),
            afterImage: _metricReadingImage(after),
          );
          continue;
        }

        final id = _repositories._ids.create(context.timestamp);
        await _database.into(_database.metricReadings).insert(
              MetricReadingsCompanion.insert(
                id: id,
                metricId: metric.id,
                valueJson: normalized.valueJson,
                scalarValue: Value<double?>(normalized.scalarValue),
                scalarEntered: Value<String?>(normalized.scalarEntered),
                atTime: Value<DateTime?>(normalized.atTime),
                windowStartedAt: Value<DateTime?>(
                  normalized.windowStartedAt,
                ),
                windowEndedAt: Value<DateTime?>(normalized.windowEndedAt),
                provenance: MetricReadingProvenance.integration.name,
                source: normalized.source,
                externalId: Value<String?>(normalized.externalId),
                comment: Value<String?>(normalized.comment),
                updatedAt: context.timestamp,
              ),
            );
        final after = await _requireReadingRow(id);
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.metricReadingsTable,
          entityId: id,
          beforeImage: null,
          afterImage: _metricReadingImage(after),
        );
        ids.add(id);
      }
      return List<String>.unmodifiable(ids);
    });
  }

  Future<void> softDeleteReading(
    String id, {
    String actor = 'app',
  }) {
    final context = _repositories._writeContexts.create(actor: actor);

    return _database.transaction(() async {
      final before = await _requireActiveReadingRow(id);
      await _archiveReadingRow(before, context);
    });
  }

  /// Archives the live Reading [before] with a tombstone and appends its
  /// Activity Log entry under [context]. The caller owns the transaction, so
  /// several Readings (every row of one Lab Result) can share one Batch and
  /// one undo.
  Future<void> _archiveReadingRow(
    MetricReadingRow before,
    WriteContext context,
  ) async {
    await (_database.update(_database.metricReadings)
          ..where((row) => row.id.equals(before.id)))
        .write(
      MetricReadingsCompanion(
        updatedAt: Value<DateTime>(context.timestamp),
        deletedAt: Value<DateTime?>(context.timestamp),
      ),
    );
    final after = await _requireReadingRow(before.id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricReadingsTable,
      entityId: before.id,
      beforeImage: _metricReadingImage(before),
      afterImage: _metricReadingImage(after),
    );
  }

  Future<String> _createMetric(
    MetricDraft draft,
    WriteContext context,
  ) async {
    final normalized = _normalizeMetricDraft(draft);
    final id = _repositories._ids.create(context.timestamp);
    await _database.into(_database.metrics).insert(
          MetricsCompanion.insert(
            id: id,
            name: normalized.name,
            unit: normalized.unit,
            valueShape: normalized.valueShape.name,
            metricGroup: normalized.group.name,
            goalType: Value<String?>(normalized.goalType?.name),
            goalTargetValue: Value<double?>(normalized.goalTargetValue),
            enabled: Value<bool>(normalized.enabled),
            pinned: Value<bool>(normalized.pinned),
            sortOrder: normalized.sortOrder!,
            labTestKey: Value<String?>(normalized.labTestKey),
            updatedAt: context.timestamp,
          ),
        );
    final after = await _requireMetricRow(id);
    await _repositories._activityLogWriter.append(
      context,
      entityTable: AppDatabase.metricsTable,
      entityId: id,
      beforeImage: null,
      afterImage: _metricImage(after),
    );
    return id;
  }

  Future<MetricRow> _requireActiveMetric(String id) async {
    final row = await (_database.select(_database.metrics)
          ..where((row) => row.id.equals(id) & row.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Metric not found: $id.');
    }
    return row;
  }

  Future<MetricRow> _requireMetricRow(String id) async {
    final row = await (_database.select(_database.metrics)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Metric not found: $id.');
    }
    return row;
  }

  Future<MetricReadingRow> _requireReadingRow(String id) async {
    final row = await (_database.select(_database.metricReadings)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Metric Reading not found: $id.');
    }
    return row;
  }

  Future<MetricReadingRow> _requireActiveReadingRow(String id) async {
    final row = await (_database.select(_database.metricReadings)
          ..where((row) => row.id.equals(id) & row.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) {
      throw StateError('Metric Reading not found: $id.');
    }
    return row;
  }

  Future<MetricReadingRow?> _findIntegrationReadingByImportKey({
    required String source,
    required String externalId,
  }) async {
    final rows = await (_database.select(_database.metricReadings)
          ..where(
            (row) =>
                row.provenance
                    .equals(MetricReadingProvenance.integration.name) &
                row.source.equals(source) &
                row.externalId.equals(externalId),
          )
          ..orderBy([
            (row) => OrderingTerm.desc(row.updatedAt),
            (row) => OrderingTerm.desc(row.id),
          ]))
        .get();
    if (rows.isEmpty) {
      return null;
    }
    for (final row in rows) {
      if (row.deletedAt != null) {
        return row;
      }
    }
    return rows.first;
  }

  Future<void> _writeMetricReadingValues(
    String id,
    _NormalizedMetricReadingValues normalized, {
    required DateTime updatedAt,
    String? metricId,
    MetricReadingProvenance? provenance,
    String? source,
    String? externalId,
  }) {
    return (_database.update(_database.metricReadings)
          ..where((row) => row.id.equals(id)))
        .write(
      MetricReadingsCompanion(
        metricId:
            metricId == null ? const Value<String>.absent() : Value(metricId),
        valueJson: Value<String>(normalized.valueJson),
        scalarValue: Value<double?>(normalized.scalarValue),
        scalarEntered: Value<String?>(normalized.scalarEntered),
        atTime: Value<DateTime?>(normalized.atTime),
        windowStartedAt: Value<DateTime?>(normalized.windowStartedAt),
        windowEndedAt: Value<DateTime?>(normalized.windowEndedAt),
        provenance: provenance == null
            ? const Value<String>.absent()
            : Value(provenance.name),
        source: source == null ? const Value<String>.absent() : Value(source),
        externalId: externalId == null
            ? const Value<String?>.absent()
            : Value<String?>(externalId),
        comment: Value<String?>(normalized.comment),
        updatedAt: Value<DateTime>(updatedAt),
      ),
    );
  }

  SimpleSelectStatement<$MetricsTable, MetricRow> _activeMetricQuery() {
    return _database.select(_database.metrics)
      ..where((row) => row.deletedAt.isNull())
      ..orderBy([
        (row) => OrderingTerm.desc(row.pinned),
        (row) => OrderingTerm.asc(row.sortOrder),
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  SimpleSelectStatement<$MetricsTable, MetricRow> _monitoringMetricQuery() {
    return _database.select(_database.metrics)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.enabled.equals(true) &
            row.valueShape.equals(MetricValueShape.scalar.name) &
            row.metricGroup.equals(MetricGroup.monitoring.name),
      )
      ..orderBy([
        (row) => OrderingTerm.asc(row.sortOrder),
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ]);
  }

  SimpleSelectStatement<$MetricsTable, MetricRow> _monitoringMetricByNameQuery(
    String name,
  ) {
    return _database.select(_database.metrics)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.enabled.equals(true) &
            row.valueShape.equals(MetricValueShape.scalar.name) &
            row.metricGroup.equals(MetricGroup.monitoring.name) &
            row.name.equals(name),
      )
      ..orderBy([
        (row) => OrderingTerm.asc(row.sortOrder),
        (row) => OrderingTerm.asc(row.name),
        (row) => OrderingTerm.asc(row.id),
      ])
      ..limit(1);
  }

  SimpleSelectStatement<$MetricReadingsTable, MetricReadingRow>
      _latestMetricReadingRows(
    String metricId, {
    required int limit,
  }) {
    return _database.select(_database.metricReadings)
      ..where(
        (row) =>
            row.deletedAt.isNull() &
            row.metricId.equals(metricId) &
            (row.atTime.isNotNull() |
                (row.windowStartedAt.isNotNull() &
                    row.windowEndedAt.isNotNull())),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.atTime),
        (row) => OrderingTerm.desc(row.windowEndedAt),
        (row) => OrderingTerm.desc(row.id),
      ])
      ..limit(limit);
  }

  List<MonitoringMetricSummary> _monitoringSummariesFromRows(
    List<MetricRow> metricRows,
    Map<String, List<MetricReadingRow>> readingRowsByMetricId,
  ) {
    final summaries = <MonitoringMetricSummary>[];
    for (final metricRow in metricRows) {
      final readingRows =
          readingRowsByMetricId[metricRow.id] ?? const <MetricReadingRow>[];
      if (readingRows.isEmpty) {
        continue;
      }

      summaries.add(
        MonitoringMetricSummary(
          metric: _metricRecordFromRow(metricRow),
          latestReading: _metricReadingRecordFromRow(readingRows.first),
          previousReading: readingRows.length < 2
              ? null
              : _metricReadingRecordFromRow(readingRows[1]),
        ),
      );
    }
    return List<MonitoringMetricSummary>.unmodifiable(summaries);
  }

  List<MetricSummary> _metricSummariesFromRows(
    List<MetricRow> metricRows,
    Map<String, List<MetricReadingRow>> readingRowsByMetricId,
  ) {
    return List<MetricSummary>.unmodifiable(
      metricRows.map((metricRow) {
        final readingRows =
            readingRowsByMetricId[metricRow.id] ?? const <MetricReadingRow>[];
        return MetricSummary(
          metric: _metricRecordFromRow(metricRow),
          latestReading: readingRows.isEmpty
              ? null
              : _metricReadingRecordFromRow(readingRows.first),
          previousReading: readingRows.length < 2
              ? null
              : _metricReadingRecordFromRow(readingRows[1]),
        );
      }),
    );
  }

  List<MetricOptionRecord> _metricOptionsFromRows(List<MetricRow> rows) {
    return rows.map(_metricOptionFromRow).toList(growable: false);
  }

  MetricOptionRecord _metricOptionFromRow(MetricRow row) {
    return MetricOptionRecord(id: row.id, name: row.name);
  }

  bool _sameMetricOptionRecords(
    List<MetricOptionRecord>? left,
    List<MetricOptionRecord> right,
  ) {
    return _sameListBy(left, right, _sameMetricOptionRecord);
  }

  bool _sameMetricOptionRecord(
    MetricOptionRecord left,
    MetricOptionRecord right,
  ) {
    return left.id == right.id && left.name == right.name;
  }

  bool _sameMetricSummaries(
    List<MetricSummary>? left,
    List<MetricSummary> right,
  ) {
    return _sameListBy(left, right, _sameMetricSummary);
  }

  bool _sameMetricSummary(MetricSummary left, MetricSummary right) {
    return _sameMetricRecord(left.metric, right.metric) &&
        _sameNullableMetricReadingRecord(
          left.latestReading,
          right.latestReading,
        ) &&
        _sameNullableMetricReadingRecord(
          left.previousReading,
          right.previousReading,
        );
  }

  bool _sameMonitoringMetricSummaries(
    List<MonitoringMetricSummary>? left,
    List<MonitoringMetricSummary> right,
  ) {
    return _sameListBy(left, right, _sameMonitoringMetricSummary);
  }

  bool _sameMonitoringMetricSummary(
    MonitoringMetricSummary left,
    MonitoringMetricSummary right,
  ) {
    return _sameMetricRecord(left.metric, right.metric) &&
        _sameMetricReadingRecord(left.latestReading, right.latestReading) &&
        _sameNullableMetricReadingRecord(
          left.previousReading,
          right.previousReading,
        );
  }

  bool _sameNullableMetricReadingRecord(
    MetricReadingRecord? left,
    MetricReadingRecord? right,
  ) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return _sameMetricReadingRecord(left, right);
  }

  bool _sameMetricSeriesData(
    MetricSeriesData? left,
    MetricSeriesData? right,
  ) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return false;
    }
    return _sameMetricRecord(left.metric, right.metric) &&
        _sameMetricReadingRecords(left.readings, right.readings);
  }

  bool _sameMetricRecord(MetricRecord left, MetricRecord right) {
    return left.id == right.id &&
        left.name == right.name &&
        left.unit == right.unit &&
        left.valueShape == right.valueShape &&
        left.group == right.group &&
        left.goalType == right.goalType &&
        left.goalTargetValue == right.goalTargetValue &&
        left.enabled == right.enabled &&
        left.pinned == right.pinned &&
        left.sortOrder == right.sortOrder &&
        left.updatedAt == right.updatedAt &&
        left.deletedAt == right.deletedAt;
  }

  bool _sameMetricReadingRecords(
    List<MetricReadingRecord> left,
    List<MetricReadingRecord> right,
  ) {
    return _sameListBy(left, right, _sameMetricReadingRecord);
  }

  bool _sameMetricReadingRecord(
    MetricReadingRecord left,
    MetricReadingRecord right,
  ) {
    return left.id == right.id &&
        left.metricId == right.metricId &&
        left.valueJson == right.valueJson &&
        left.scalarValue == right.scalarValue &&
        left.scalarEntered == right.scalarEntered &&
        left.atTime == right.atTime &&
        left.windowStartedAt == right.windowStartedAt &&
        left.windowEndedAt == right.windowEndedAt &&
        left.provenance == right.provenance &&
        left.source == right.source &&
        left.externalId == right.externalId &&
        left.comment == right.comment &&
        left.updatedAt == right.updatedAt &&
        left.deletedAt == right.deletedAt;
  }

  List<MetricSeriesData> _metricSeriesDataListFromRows(
    List<MetricRow> metricRows,
    List<MetricReadingRow> readingRows,
  ) {
    final readingsByMetricId = <String, List<MetricReadingRecord>>{};
    for (final row in readingRows) {
      readingsByMetricId
          .putIfAbsent(row.metricId, () => <MetricReadingRecord>[])
          .add(_metricReadingRecordFromRow(row));
    }

    return List<MetricSeriesData>.unmodifiable(
      metricRows.map((metricRow) {
        return MetricSeriesData(
          metric: _metricRecordFromRow(metricRow),
          readings: List<MetricReadingRecord>.unmodifiable(
            readingsByMetricId[metricRow.id] ?? const <MetricReadingRecord>[],
          ),
        );
      }),
    );
  }

  bool _sameMetricSeriesDataList(
    List<MetricSeriesData>? left,
    List<MetricSeriesData> right,
  ) {
    return _sameListBy(left, right, _sameMetricSeriesData);
  }

  MetricDraft _normalizeMetricDraft(MetricDraft draft) {
    final name = draft.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(draft.name, 'name', 'Name is required.');
    }
    final unit = draft.unit.trim();
    if (unit.isEmpty) {
      throw ArgumentError.value(draft.unit, 'unit', 'Unit is required.');
    }
    final targetValue = draft.goalTargetValue;
    if (targetValue != null && !targetValue.isFinite) {
      throw ArgumentError.value(
        targetValue,
        'goalTargetValue',
        'Goal target value must be finite.',
      );
    }
    return MetricDraft(
      name: name,
      unit: unit,
      valueShape: draft.valueShape,
      group: draft.group,
      goalType: draft.goalType,
      goalTargetValue: targetValue,
      enabled: draft.enabled,
      pinned: draft.pinned,
      sortOrder: draft.sortOrder,
      labTestKey: draft.labTestKey,
    );
  }

  _NormalizedMetricReadingDraft _normalizeManualReadingDraft(
    ManualMetricReadingDraft draft, {
    required MetricRow metric,
  }) {
    final source = draft.source.trim();
    if (source.isEmpty) {
      throw ArgumentError.value(draft.source, 'source', 'Source is required.');
    }
    final externalId = _normalizeOptionalText(draft.externalId);
    final values = _normalizeMetricReadingValues(
      valueEntered: draft.valueEntered,
      atTime: draft.atTime,
      windowStartedAt: draft.windowStartedAt,
      windowEndedAt: draft.windowEndedAt,
      comment: draft.comment,
      metric: metric,
      lab: draft.lab,
      localDateTime: draft.localDateTime,
      timezoneOffsetMinutes: draft.timezoneOffsetMinutes,
      shapeErrorMessage:
          'Manual scalar Reading requires a scalar Metric: ${metric.id}.',
    );
    return _NormalizedMetricReadingDraft(
      values: values,
      source: source,
      externalId: externalId,
    );
  }

  _NormalizedMetricReadingValues _normalizeMetricReadingUpdateDraft(
    MetricReadingUpdateDraft draft, {
    required MetricRow metric,
  }) {
    return _normalizeMetricReadingValues(
      valueEntered: draft.valueEntered,
      atTime: draft.atTime,
      windowStartedAt: draft.windowStartedAt,
      windowEndedAt: draft.windowEndedAt,
      comment: draft.comment,
      metric: metric,
      shapeErrorMessage:
          'Scalar Reading update requires a scalar Metric: ${metric.id}.',
    );
  }

  _NormalizedMetricReadingDraft _normalizeIntegrationReadingDraft(
    IntegrationMetricReadingDraft draft, {
    required MetricRow metric,
  }) {
    final source = draft.source.trim();
    if (source.isEmpty) {
      throw ArgumentError.value(draft.source, 'source', 'Source is required.');
    }
    final externalId = _normalizeOptionalText(draft.externalId);
    if (externalId == null) {
      throw ArgumentError.value(
        draft.externalId,
        'externalId',
        'Integration Reading externalId is required.',
      );
    }
    final values = _normalizeMetricReadingValues(
      valueEntered: draft.valueEntered,
      atTime: draft.atTime,
      windowStartedAt: draft.windowStartedAt,
      windowEndedAt: draft.windowEndedAt,
      comment: draft.comment,
      metric: metric,
      shapeErrorMessage:
          'Integration scalar Reading requires a scalar Metric: ${metric.id}.',
    );
    return _NormalizedMetricReadingDraft(
      values: values,
      source: source,
      externalId: externalId,
    );
  }

  _NormalizedMetricReadingValues _normalizeMetricReadingValues({
    required String valueEntered,
    required DateTime? atTime,
    required DateTime? windowStartedAt,
    required DateTime? windowEndedAt,
    required String? comment,
    required MetricRow metric,
    required String shapeErrorMessage,
    LabFields? lab,
    String? localDateTime,
    int? timezoneOffsetMinutes,
  }) {
    final metricShape = MetricValueShape.values.byName(metric.valueShape);
    if (metricShape != MetricValueShape.scalar) {
      throw StateError(shapeErrorMessage);
    }
    final labTestKey = metric.labTestKey;

    // The shared module is golden-vectored against the server, so a Reading
    // stored here is byte-identical to one an agent writes. Its warnings
    // (window preferred over an instant, reordered bounds) have no UI channel
    // on this path; the normalized anchor already reflects them.
    //
    // A Lab Metric (non-null labTestKey) also sends the draft's `lab` and its
    // entered unit, the Lab Test's canonical unit (docs/designs/lab-results.md,
    // "Collection-based manual entry"). Every other Metric sends exactly what
    // it sent before Lab Results, so its rows stay byte-identical.
    final normalized = normalizeMetricReading(<String, Object?>{
      'metric': <String, Object?>{
        'valueShape': metric.valueShape,
        'unit': metric.unit,
        if (labTestKey != null) 'labTestKey': labTestKey,
      },
      'value': <String, Object?>{
        'shape': metric.valueShape,
        'entered': valueEntered,
        if (labTestKey != null)
          'unit': labTestByKey(labTestKey)?.unit ?? metric.unit,
        if (lab != null) 'lab': encodeLab(lab),
      },
      // A local anchor (a Lab Result's collection time) replaces `atTime`;
      // the normaliser derives the stored instant from it.
      'timeAnchor': localDateTime != null
          ? <String, Object?>{
              'localDateTime': localDateTime,
              'timezoneOffsetMinutes': timezoneOffsetMinutes,
            }
          : <String, Object?>{
              if (atTime != null) 'atTime': atTime.toUtc().toIso8601String(),
              if (windowStartedAt != null)
                'windowStartedAt': windowStartedAt.toUtc().toIso8601String(),
              if (windowEndedAt != null)
                'windowEndedAt': windowEndedAt.toUtc().toIso8601String(),
            },
    });

    final valueJson = normalized['valueJson']! as String;
    return _NormalizedMetricReadingValues(
      valueJson: valueJson,
      // Null for a Limit Result (`< 1`), whose bound lives only in `lab.limit`.
      scalarValue: (normalized['scalarValue'] as num?)?.toDouble(),
      // A Lab Result's scalarEntered is the normalised canonical `entered`
      // (`<= 1` for a typed `≤ 1`), so the two columns never disagree.
      scalarEntered: labTestKey != null
          ? (jsonDecode(valueJson) as Map<String, Object?>)['entered']!
              as String
          : valueEntered.trim(),
      atTime: _parseOptionalUtc(normalized['atTime']),
      windowStartedAt: _parseOptionalUtc(normalized['windowStartedAt']),
      windowEndedAt: _parseOptionalUtc(normalized['windowEndedAt']),
      comment: _normalizeOptionalText(comment),
    );
  }

  DateTime? _parseOptionalUtc(Object? value) {
    return value == null ? null : DateTime.parse(value as String).toUtc();
  }
}

class ActivityLogRepository {
  const ActivityLogRepository._(this._repositories);

  final TrainingRepositories _repositories;

  AppDatabase get _database => _repositories.database;

  Future<List<ActivityLogEntry>> listEntries() async {
    final rows = await _activityLogQuery().get();
    return rows.map(_activityLogEntryFromRow).toList(growable: false);
  }

  Future<List<ActivityLogEntry>> listEntriesSince(DateTime cutoff) async {
    final rows = await _activityLogQuery(
      occurredAtOnOrAfter: cutoff.toUtc(),
      newestFirst: true,
    ).get();
    return rows.map(_activityLogEntryFromRow).toList(growable: false);
  }

  Stream<List<ActivityLogEntry>> watchEntriesSince(DateTime cutoff) {
    return _activityLogQuery(
      occurredAtOnOrAfter: cutoff.toUtc(),
      newestFirst: true,
    ).watch().map(
          (rows) => rows.map(_activityLogEntryFromRow).toList(growable: false),
        );
  }

  Future<ActivityLogUndoResult> undoBatch(
    String batchId, {
    String actor = 'app',
  }) {
    return _database.transaction(() async {
      final entries = await _listEntriesForBatch(batchId);
      if (entries.isEmpty) {
        throw StateError('Activity batch not found: $batchId.');
      }

      // A row the batch wrote more than once (the Update merge dissolving
      // two groups renumbers the one after both) is checked only against
      // its last entry: the earlier after-images were superseded inside the
      // batch itself, and reversing every entry in reverse order still ends
      // on the first entry's before-image.
      final lastEntryIdByEntity = <(String, String), String>{
        for (final entry in entries)
          (entry.entityTable, entry.entityId): entry.id,
      };
      final conflicts = <ActivityLogUndoConflict>[];
      for (final entry in entries) {
        if (lastEntryIdByEntity[(entry.entityTable, entry.entityId)] !=
            entry.id) {
          continue;
        }
        final expected = entry.afterImage;
        final current = await _currentImageFor(
          entityTable: entry.entityTable,
          entityId: entry.entityId,
        );
        if (current == null) {
          conflicts.add(
            ActivityLogUndoConflict(
              entryId: entry.id,
              entityTable: entry.entityTable,
              entityId: entry.entityId,
              reason: ActivityLogUndoConflictReason.missing,
              expectedImage: expected,
              currentImage: null,
            ),
          );
          continue;
        }
        if (expected == null ||
            !_activityImagesEqualForEntity(
              entry.entityTable,
              current,
              expected,
            )) {
          conflicts.add(
            ActivityLogUndoConflict(
              entryId: entry.id,
              entityTable: entry.entityTable,
              entityId: entry.entityId,
              reason: expected == null
                  ? ActivityLogUndoConflictReason.unsupported
                  : ActivityLogUndoConflictReason.stale,
              expectedImage: expected,
              currentImage: current,
            ),
          );
        }
      }

      if (conflicts.isEmpty) {
        conflicts.addAll(
          await _templateGroupMemberUndoConflicts(entries),
        );
        conflicts.addAll(await _mealDependentUndoConflicts(entries));
        conflicts.addAll(await _purposeUndoConflicts(entries));
      }

      if (conflicts.isNotEmpty) {
        return ActivityLogUndoResult(
          originalBatchId: batchId,
          undoBatchId: null,
          appliedEntries: const <ActivityLogEntry>[],
          conflicts: List<ActivityLogUndoConflict>.unmodifiable(conflicts),
        );
      }

      final context = _repositories._writeContexts.create(actor: actor);
      final appliedEntries = <ActivityLogEntry>[];
      final routineUndoScope = _routineUndoScope(entries);
      for (final entry in entries.reversed) {
        final before = await _currentImageFor(
          entityTable: entry.entityTable,
          entityId: entry.entityId,
        );
        final target = _inverseImageForUndo(entry, context.timestamp);
        await _writeImageFor(
          entityTable: entry.entityTable,
          entityId: entry.entityId,
          image: target,
        );
        final after = await _currentImageFor(
          entityTable: entry.entityTable,
          entityId: entry.entityId,
        );
        await _repositories._activityLogWriter.append(
          context,
          entityTable: entry.entityTable,
          entityId: entry.entityId,
          beforeImage: before,
          afterImage: after,
        );
        appliedEntries.add(entry);
      }
      await _normalizeRoutineEntriesAfterUndo(
        routineUndoScope,
        context,
      );

      return ActivityLogUndoResult(
        originalBatchId: batchId,
        undoBatchId: context.batchId,
        appliedEntries: List<ActivityLogEntry>.unmodifiable(appliedEntries),
        conflicts: const <ActivityLogUndoConflict>[],
      );
    });
  }

  Future<List<ActivityLogUndoConflict>> _templateGroupMemberUndoConflicts(
    List<ActivityLogEntry> entries,
  ) async {
    final memberEntries = entries
        .where(
          (entry) => entry.entityTable == AppDatabase.templateGroupMembersTable,
        )
        .toList(growable: false);
    if (memberEntries.isEmpty) {
      return const <ActivityLogUndoConflict>[];
    }

    final targetsById = <String, Map<String, Object?>>{};
    final activeTargetsByExerciseId = <String, List<ActivityLogEntry>>{};
    for (final entry in memberEntries) {
      final source = entry.beforeImage ?? entry.afterImage;
      if (source == null) {
        continue;
      }
      final target = Map<String, Object?>.from(source);
      if (entry.beforeImage == null) {
        target['deleted_at'] = 'undo-tombstone';
      }
      targetsById[entry.entityId] = target;
      if (target['deleted_at'] == null) {
        final templateExerciseId =
            _activityRequiredString(target, 'template_exercise_id');
        activeTargetsByExerciseId
            .putIfAbsent(
              templateExerciseId,
              () => <ActivityLogEntry>[],
            )
            .add(entry);
      }
    }
    if (activeTargetsByExerciseId.isEmpty) {
      return const <ActivityLogUndoConflict>[];
    }

    final conflictingEntryIds = <String>{};
    for (final targetEntries in activeTargetsByExerciseId.values) {
      if (targetEntries.length > 1) {
        conflictingEntryIds.addAll(
          targetEntries.map((entry) => entry.id),
        );
      }
    }
    final activeRows = await (_database.select(_database.templateGroupMembers)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.templateExerciseId.isIn(
                  activeTargetsByExerciseId.keys,
                ),
          ))
        .get();
    for (final row in activeRows) {
      final targetEntries = activeTargetsByExerciseId[row.templateExerciseId]!;
      for (final targetEntry in targetEntries) {
        if (row.id == targetEntry.entityId) {
          continue;
        }
        final conflictingTarget = targetsById[row.id];
        if (conflictingTarget != null &&
            conflictingTarget['deleted_at'] != null) {
          continue;
        }
        conflictingEntryIds.add(targetEntry.id);
      }
    }

    final conflicts = <ActivityLogUndoConflict>[];
    for (final entry in memberEntries) {
      if (!conflictingEntryIds.contains(entry.id)) {
        continue;
      }
      conflicts.add(
        ActivityLogUndoConflict(
          entryId: entry.id,
          entityTable: entry.entityTable,
          entityId: entry.entityId,
          reason: ActivityLogUndoConflictReason.stale,
          expectedImage: entry.afterImage,
          currentImage: await _currentImageFor(
            entityTable: entry.entityTable,
            entityId: entry.entityId,
          ),
        ),
      );
    }
    return List<ActivityLogUndoConflict>.unmodifiable(conflicts);
  }

  /// Refuses undoing the Batch that created a Meal once that Meal holds an
  /// active Food Entry this Batch did not create (meal-logging.md §7).
  ///
  /// Undo is all-or-nothing, and archiving the Meal would leave such an entry
  /// in an archived Meal, so the whole undo reports one
  /// [ActivityLogUndoConflictReason.dependent] conflict on the Meal's entry
  /// instead of a partial undo (Alternative G). Entries added by other local
  /// Batches and entries that arrived by sync count alike; archived entries
  /// don't. Edits by other Batches to an entry this Batch created are the
  /// stale check's business, not this one's.
  Future<List<ActivityLogUndoConflict>> _mealDependentUndoConflicts(
    List<ActivityLogEntry> entries,
  ) async {
    final createdMealEntries = entries
        .where(
          (entry) =>
              entry.entityTable == AppDatabase.mealsTable &&
              entry.beforeImage == null,
        )
        .toList(growable: false);
    if (createdMealEntries.isEmpty) {
      return const <ActivityLogUndoConflict>[];
    }
    final createdFoodEntryIds = <String>{
      for (final entry in entries)
        if (entry.entityTable == AppDatabase.foodEntriesTable &&
            entry.beforeImage == null)
          entry.entityId,
    };

    final conflicts = <ActivityLogUndoConflict>[];
    for (final mealEntry in createdMealEntries) {
      final activeFoodEntries = await (_database.select(_database.foodEntries)
            ..where(
              (row) =>
                  row.mealId.equals(mealEntry.entityId) &
                  row.deletedAt.isNull(),
            ))
          .get();
      final hasDependent = activeFoodEntries.any(
        (row) => !createdFoodEntryIds.contains(row.id),
      );
      if (!hasDependent) {
        continue;
      }
      conflicts.add(
        ActivityLogUndoConflict(
          entryId: mealEntry.id,
          entityTable: mealEntry.entityTable,
          entityId: mealEntry.entityId,
          reason: ActivityLogUndoConflictReason.dependent,
          expectedImage: mealEntry.afterImage,
          currentImage: await _currentImageFor(
            entityTable: mealEntry.entityTable,
            entityId: mealEntry.entityId,
          ),
        ),
      );
    }
    return List<ActivityLogUndoConflict>.unmodifiable(conflicts);
  }

  /// Refuses an undo that would bring back a Purpose name another active
  /// Purpose now holds: two active Purposes never share a name, trimmed and
  /// case-insensitive (docs/designs/compound-purposes.md, D8). That covers
  /// undoing an archive and undoing a rename. An entry that leaves the name as
  /// it is (a reorder) brings nothing back, so it can't conflict, and undoing a
  /// create only tombstones the row. Undo stays all-or-nothing, so one conflict
  /// refuses the whole Batch.
  Future<List<ActivityLogUndoConflict>> _purposeUndoConflicts(
    List<ActivityLogEntry> entries,
  ) async {
    final purposeEntries = entries
        .where((entry) => entry.entityTable == AppDatabase.purposesTable)
        .toList(growable: false);
    if (purposeEntries.isEmpty) {
      return const <ActivityLogUndoConflict>[];
    }
    final batchIds = purposeEntries.map((entry) => entry.entityId).toSet();
    final otherActive = await (_database.select(_database.purposes)
          ..where((row) => row.deletedAt.isNull()))
        .get();
    final otherNameKeys = <String>{
      for (final row in otherActive)
        if (!batchIds.contains(row.id)) purposeNameKey(row.name),
    };

    final conflicts = <ActivityLogUndoConflict>[];
    for (final entry in purposeEntries) {
      final before = entry.beforeImage;
      if (before == null ||
          _activityNullableDateTime(before, 'deleted_at') != null) {
        continue;
      }
      final restoredKey =
          purposeNameKey(_activityRequiredString(before, 'name'));
      final after = entry.afterImage;
      final bringsNameBack = after == null ||
          _activityNullableDateTime(after, 'deleted_at') != null ||
          purposeNameKey(_activityRequiredString(after, 'name')) != restoredKey;
      if (!bringsNameBack || !otherNameKeys.contains(restoredKey)) {
        continue;
      }
      conflicts.add(
        ActivityLogUndoConflict(
          entryId: entry.id,
          entityTable: entry.entityTable,
          entityId: entry.entityId,
          reason: ActivityLogUndoConflictReason.duplicatePurposeName,
          expectedImage: after,
          currentImage: await _currentImageFor(
            entityTable: entry.entityTable,
            entityId: entry.entityId,
          ),
        ),
      );
    }
    return List<ActivityLogUndoConflict>.unmodifiable(conflicts);
  }

  _RoutineUndoScope _routineUndoScope(List<ActivityLogEntry> entries) {
    final routineIds = <String>{};
    final cadenceChangedRoutineIds = <String>{};
    final entryIdsByRoutine = <String, Set<String>>{};
    for (final entry in entries) {
      if (entry.entityTable == AppDatabase.planRoutinesTable) {
        routineIds.add(entry.entityId);
        final before = entry.beforeImage;
        final after = entry.afterImage;
        if (before != null &&
            after != null &&
            (before['cadence_kind'] != after['cadence_kind'] ||
                before['cadence_window'] != after['cadence_window'])) {
          cadenceChangedRoutineIds.add(entry.entityId);
        }
        continue;
      }
      if (entry.entityTable != AppDatabase.routineEntriesTable) {
        continue;
      }
      final image = entry.beforeImage ?? entry.afterImage;
      if (image == null) {
        continue;
      }
      final routineId = _activityRequiredString(image, 'routine_id');
      routineIds.add(routineId);
      entryIdsByRoutine
          .putIfAbsent(routineId, () => <String>{})
          .add(entry.entityId);
    }
    return _RoutineUndoScope(
      routineIds: routineIds,
      cadenceChangedRoutineIds: cadenceChangedRoutineIds,
      entryIdsByRoutine: entryIdsByRoutine,
    );
  }

  Future<void> _normalizeRoutineEntriesAfterUndo(
    _RoutineUndoScope scope,
    WriteContext context,
  ) async {
    for (final routineId in scope.routineIds.toList()..sort()) {
      final routine = await (_database.select(_database.planRoutines)
            ..where((row) => row.id.equals(routineId)))
          .getSingleOrNull();
      if (routine == null) {
        continue;
      }
      final cadence = _cadenceFromRow(routine);
      final rows = await (_database.select(_database.routineEntries)
            ..where(
              (row) => row.routineId.equals(routineId) & row.deletedAt.isNull(),
            )
            ..orderBy([
              (row) => OrderingTerm.asc(row.position),
              (row) => OrderingTerm.asc(row.id),
            ]))
          .get();
      for (var position = 0; position < rows.length; position += 1) {
        final before = rows[position];
        final slot = scope.cadenceChangedRoutineIds.contains(routineId) &&
                !(scope.entryIdsByRoutine[routineId]?.contains(before.id) ??
                    false)
            ? defaultRoutineEntrySlot(position, cadence)
            : reconciledRoutineEntrySlot(
                before.slot,
                position: position,
                cadence: cadence,
              );
        if (before.position == position && before.slot == slot) {
          continue;
        }
        final updatedAt = context.timestamp.isAfter(before.updatedAt)
            ? context.timestamp
            : before.updatedAt.add(const Duration(seconds: 1));
        await (_database.update(_database.routineEntries)
              ..where((row) => row.id.equals(before.id)))
            .write(
          RoutineEntriesCompanion(
            position: Value<int>(position),
            slot: Value<int?>(slot),
            updatedAt: Value<DateTime>(updatedAt),
          ),
        );
        final after = await (_database.select(_database.routineEntries)
              ..where((row) => row.id.equals(before.id)))
            .getSingle();
        await _repositories._activityLogWriter.append(
          context,
          entityTable: AppDatabase.routineEntriesTable,
          entityId: before.id,
          beforeImage: _routineEntryImage(before),
          afterImage: _routineEntryImage(after),
        );
      }
    }
  }

  Future<List<ActivityLogEntry>> _listEntriesForBatch(String batchId) async {
    final rows = await (_database.select(_database.activityLog)
          ..where(
            (row) => row.deletedAt.isNull() & row.batchId.equals(batchId),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.occurredAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
    return rows.map(_activityLogEntryFromRow).toList(growable: false);
  }

  SimpleSelectStatement<$ActivityLogTable, ActivityLogRow> _activityLogQuery({
    DateTime? occurredAtOnOrAfter,
    bool newestFirst = false,
  }) {
    final query = _database.select(_database.activityLog)
      ..where((row) => row.deletedAt.isNull());
    if (occurredAtOnOrAfter != null) {
      query.where(
        (row) => row.occurredAt.isBiggerOrEqualValue(occurredAtOnOrAfter),
      );
    }
    query.orderBy([
      (row) => newestFirst
          ? OrderingTerm.desc(row.occurredAt)
          : OrderingTerm.asc(row.occurredAt),
      (row) =>
          newestFirst ? OrderingTerm.desc(row.id) : OrderingTerm.asc(row.id),
    ]);
    return query;
  }

  Future<Map<String, Object?>?> _currentImageFor({
    required String entityTable,
    required String entityId,
  }) async {
    switch (entityTable) {
      case AppDatabase.exerciseCategoriesTable:
        final row = await (_database.select(_database.exerciseCategories)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _exerciseCategoryImage(row);
      case AppDatabase.focusesTable:
        return _repositories.focuses._imageFor(entityId);
      case AppDatabase.purposesTable:
        return _repositories.protocols.purposes._imageFor(entityId);
      case AppDatabase.exercisesTable:
        final row = await (_database.select(_database.exercises)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _exerciseImage(row);
      case AppDatabase.workoutSessionsTable:
        final row = await (_database.select(_database.workoutSessions)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _workoutSessionImage(row);
      case AppDatabase.mealTypesTable:
        final row = await (_database.select(_database.mealTypes)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _mealTypeImage(row);
      case AppDatabase.mealsTable:
        final row = await (_database.select(_database.meals)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _mealImage(row);
      case AppDatabase.foodsTable:
        final row = await (_database.select(_database.foods)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _foodImage(row);
      case AppDatabase.foodEntriesTable:
        final row = await (_database.select(_database.foodEntries)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _foodEntryImage(row);
      case AppDatabase.nutritionGoalsTable:
        final row = await (_database.select(_database.nutritionGoals)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _nutritionGoalImage(row);
      case AppDatabase.userProfileSectionsTable:
        final row = await (_database.select(_database.userProfileSections)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _userProfileSectionImage(row);
      case AppDatabase.workoutExercisesTable:
        final row = await (_database.select(_database.workoutExercises)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _workoutExerciseImage(row);
      case AppDatabase.exerciseGroupsTable:
        final row = await (_database.select(_database.exerciseGroups)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _exerciseGroupImage(row);
      case AppDatabase.exerciseGroupMembersTable:
        final row = await (_database.select(_database.exerciseGroupMembers)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _exerciseGroupMemberImage(row);
      case AppDatabase.workoutTemplatesTable:
        final row = await (_database.select(_database.workoutTemplates)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _workoutTemplateImage(row);
      case AppDatabase.templateExercisesTable:
        final row = await (_database.select(_database.templateExercises)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _templateExerciseImage(row);
      case AppDatabase.templateGroupsTable:
        final row = await (_database.select(_database.templateGroups)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _templateGroupImage(row);
      case AppDatabase.templateGroupMembersTable:
        final row = await (_database.select(_database.templateGroupMembers)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _templateGroupMemberImage(row);
      case AppDatabase.prescriptionsTable:
        final row = await (_database.select(_database.prescriptions)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _prescriptionImage(row);
      case AppDatabase.templateLinksTable:
        final row = await (_database.select(_database.templateLinks)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        if (row == null) {
          return null;
        }
        final workout = await _repositories.workoutSessions._requireRow(
          row.workoutId,
        );
        return _templateLinkImage(row, workout: workout);
      case AppDatabase.planRoutinesTable:
        final row = await (_database.select(_database.planRoutines)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _planRoutineImage(row);
      case AppDatabase.routineEntriesTable:
        final row = await (_database.select(_database.routineEntries)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _routineEntryImage(row);
      case AppDatabase.loggedSetsTable:
        final row = await (_database.select(_database.loggedSets)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _loggedSetImage(row);
      case AppDatabase.restTimersTable:
        final row = await (_database.select(_database.restTimers)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _restTimerImage(row);
      case AppDatabase.intervalTimersTable:
        final row = await (_database.select(_database.intervalTimers)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _intervalTimerImage(row);
      case AppDatabase.measurementsTable:
        final row = await (_database.select(_database.measurements)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _measurementImage(row);
      case AppDatabase.measurementEntriesTable:
        final row = await (_database.select(_database.measurementEntries)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _measurementEntryImage(row);
      case AppDatabase.metricsTable:
        final row = await (_database.select(_database.metrics)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _metricImage(row);
      case AppDatabase.metricReadingsTable:
        final row = await (_database.select(_database.metricReadings)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _metricReadingImage(row);
      case AppDatabase.compoundsTable:
        final row = await (_database.select(_database.compounds)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _compoundImage(row);
      case AppDatabase.dosesTable:
        final row = await (_database.select(_database.doses)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _doseImage(row);
      case AppDatabase.protocolSkipsTable:
        final row = await (_database.select(_database.protocolSkips)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _protocolSkipImage(row);
      case AppDatabase.protocolsTable:
        final row = await (_database.select(_database.protocols)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _protocolImage(row);
      case AppDatabase.protocolCompoundsTable:
        final row = await (_database.select(_database.protocolCompounds)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _protocolCompoundImage(row);
      case AppDatabase.schedulesTable:
        final row = await (_database.select(_database.schedules)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _scheduleImage(row);
      case AppDatabase.protocolTargetOutcomesTable:
        final row = await (_database.select(_database.protocolTargetOutcomes)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _protocolTargetOutcomeImage(row);
      case AppDatabase.userSettingsTable:
        final row = await (_database.select(_database.userSettings)
              ..where((row) => row.id.equals(entityId)))
            .getSingleOrNull();
        return row == null ? null : _userSettingsImage(row);
      default:
        return null;
    }
  }

  Future<void> _writeImageFor({
    required String entityTable,
    required String entityId,
    required Map<String, Object?> image,
  }) {
    return switch (entityTable) {
      AppDatabase.exerciseCategoriesTable =>
        (_database.update(_database.exerciseCategories)
              ..where((row) => row.id.equals(entityId)))
            .write(_exerciseCategoryCompanionFromImage(image)),
      AppDatabase.focusesTable => (_database.update(_database.focuses)
            ..where((row) => row.id.equals(entityId)))
          .write(_focusCompanionFromImage(image)),
      AppDatabase.purposesTable => (_database.update(_database.purposes)
            ..where((row) => row.id.equals(entityId)))
          .write(_purposeCompanionFromImage(image)),
      AppDatabase.exercisesTable => (_database.update(_database.exercises)
            ..where((row) => row.id.equals(entityId)))
          .write(_exerciseCompanionFromImage(image)),
      AppDatabase.workoutSessionsTable =>
        (_database.update(_database.workoutSessions)
              ..where((row) => row.id.equals(entityId)))
            .write(_workoutSessionCompanionFromImage(image)),
      AppDatabase.mealTypesTable => (_database.update(_database.mealTypes)
            ..where((row) => row.id.equals(entityId)))
          .write(_mealTypeCompanionFromImage(image)),
      AppDatabase.mealsTable => (_database.update(_database.meals)
            ..where((row) => row.id.equals(entityId)))
          .write(_mealCompanionFromImage(image)),
      AppDatabase.foodsTable => (_database.update(_database.foods)
            ..where((row) => row.id.equals(entityId)))
          .write(_foodCompanionFromImage(image)),
      AppDatabase.foodEntriesTable => (_database.update(_database.foodEntries)
            ..where((row) => row.id.equals(entityId)))
          .write(_foodEntryCompanionFromImage(image)),
      AppDatabase.nutritionGoalsTable =>
        (_database.update(_database.nutritionGoals)
              ..where((row) => row.id.equals(entityId)))
            .write(_nutritionGoalCompanionFromImage(image)),
      AppDatabase.userProfileSectionsTable =>
        (_database.update(_database.userProfileSections)
              ..where((row) => row.id.equals(entityId)))
            .write(_userProfileSectionCompanionFromImage(image)),
      AppDatabase.workoutExercisesTable =>
        (_database.update(_database.workoutExercises)
              ..where((row) => row.id.equals(entityId)))
            .write(_workoutExerciseCompanionFromImage(image)),
      AppDatabase.exerciseGroupsTable =>
        (_database.update(_database.exerciseGroups)
              ..where((row) => row.id.equals(entityId)))
            .write(_exerciseGroupCompanionFromImage(image)),
      AppDatabase.exerciseGroupMembersTable =>
        (_database.update(_database.exerciseGroupMembers)
              ..where((row) => row.id.equals(entityId)))
            .write(_exerciseGroupMemberCompanionFromImage(image)),
      AppDatabase.workoutTemplatesTable =>
        (_database.update(_database.workoutTemplates)
              ..where((row) => row.id.equals(entityId)))
            .write(_workoutTemplateCompanionFromImage(image)),
      AppDatabase.templateExercisesTable =>
        (_database.update(_database.templateExercises)
              ..where((row) => row.id.equals(entityId)))
            .write(_templateExerciseCompanionFromImage(image)),
      AppDatabase.templateGroupsTable =>
        (_database.update(_database.templateGroups)
              ..where((row) => row.id.equals(entityId)))
            .write(_templateGroupCompanionFromImage(image)),
      AppDatabase.templateGroupMembersTable =>
        (_database.update(_database.templateGroupMembers)
              ..where((row) => row.id.equals(entityId)))
            .write(_templateGroupMemberCompanionFromImage(image)),
      AppDatabase.prescriptionsTable =>
        (_database.update(_database.prescriptions)
              ..where((row) => row.id.equals(entityId)))
            .write(_prescriptionCompanionFromImage(image)),
      AppDatabase.templateLinksTable =>
        (_database.update(_database.templateLinks)
              ..where((row) => row.id.equals(entityId)))
            .write(_templateLinkCompanionFromImage(image)),
      AppDatabase.planRoutinesTable => (_database.update(_database.planRoutines)
            ..where((row) => row.id.equals(entityId)))
          .write(_planRoutineCompanionFromImage(image)),
      AppDatabase.routineEntriesTable =>
        (_database.update(_database.routineEntries)
              ..where((row) => row.id.equals(entityId)))
            .write(_routineEntryCompanionFromImage(image)),
      AppDatabase.loggedSetsTable => (_database.update(_database.loggedSets)
            ..where((row) => row.id.equals(entityId)))
          .write(_loggedSetCompanionFromImage(image)),
      AppDatabase.restTimersTable => (_database.update(_database.restTimers)
            ..where((row) => row.id.equals(entityId)))
          .write(_restTimerCompanionFromImage(image)),
      AppDatabase.intervalTimersTable =>
        (_database.update(_database.intervalTimers)
              ..where((row) => row.id.equals(entityId)))
            .write(_intervalTimerCompanionFromImage(image)),
      AppDatabase.measurementsTable => (_database.update(_database.measurements)
            ..where((row) => row.id.equals(entityId)))
          .write(_measurementCompanionFromImage(image)),
      AppDatabase.measurementEntriesTable =>
        (_database.update(_database.measurementEntries)
              ..where((row) => row.id.equals(entityId)))
            .write(_measurementEntryCompanionFromImage(image)),
      AppDatabase.metricsTable => _writeMetricImage(entityId, image),
      AppDatabase.metricReadingsTable =>
        (_database.update(_database.metricReadings)
              ..where((row) => row.id.equals(entityId)))
            .write(_metricReadingCompanionFromImage(image)),
      AppDatabase.compoundsTable => (_database.update(_database.compounds)
            ..where((row) => row.id.equals(entityId)))
          .write(_compoundCompanionFromImage(image)),
      AppDatabase.dosesTable => (_database.update(_database.doses)
            ..where((row) => row.id.equals(entityId)))
          .write(_doseCompanionFromImage(image)),
      AppDatabase.protocolSkipsTable =>
        (_database.update(_database.protocolSkips)
              ..where((row) => row.id.equals(entityId)))
            .write(_protocolSkipCompanionFromImage(image)),
      AppDatabase.protocolsTable => (_database.update(_database.protocols)
            ..where((row) => row.id.equals(entityId)))
          .write(_protocolCompanionFromImage(image)),
      AppDatabase.protocolCompoundsTable =>
        (_database.update(_database.protocolCompounds)
              ..where((row) => row.id.equals(entityId)))
            .write(_protocolCompoundCompanionFromImage(image)),
      AppDatabase.schedulesTable => (_database.update(_database.schedules)
            ..where((row) => row.id.equals(entityId)))
          .write(_scheduleCompanionFromImage(image)),
      AppDatabase.protocolTargetOutcomesTable =>
        (_database.update(_database.protocolTargetOutcomes)
              ..where((row) => row.id.equals(entityId)))
            .write(_protocolTargetOutcomeCompanionFromImage(image)),
      AppDatabase.userSettingsTable => (_database.update(_database.userSettings)
            ..where((row) => row.id.equals(entityId)))
          .write(_userSettingsCompanionFromImage(image)),
      _ => throw StateError('Unsupported activity entity table: $entityTable.'),
    };
  }

  /// Writes a Metric image for an undo or redo. The stored key is read first
  /// because `lab_test_key` is write-once (docs/designs/lab-results.md,
  /// Storage): undoing a later edit never clears or moves it.
  Future<void> _writeMetricImage(
    String entityId,
    Map<String, Object?> image,
  ) async {
    final storedLabTestKey = await _storedMetricLabTestKey(
      _database,
      entityId,
    );
    await (_database.update(_database.metrics)
          ..where((row) => row.id.equals(entityId)))
        .write(
      _metricCompanionFromImage(image, storedLabTestKey: storedLabTestKey),
    );
  }
}

class ExerciseDraft {
  ExerciseDraft({
    required this.name,
    required this.type,
    this.defaultLoadUnit = TrainingUnit.kilogram,
    this.loadMode = ExerciseLoadMode.added,
    this.recordProfile,
    this.isUnilateral = false,
    this.usesRpe = false,
    this.categoryId,
    List<ExerciseEquipment> equipment = const <ExerciseEquipment>[],
    Iterable<String>? focusIds,
    this.notes,
  })  : equipment = List<ExerciseEquipment>.unmodifiable(equipment),
        focusIds =
            focusIds == null ? null : List<String>.unmodifiable(focusIds);

  final String name;
  final ExerciseType type;
  final TrainingUnit defaultLoadUnit;
  final ExerciseLoadMode loadMode;
  final RecordProfile? recordProfile;
  final bool isUnilateral;
  final bool usesRpe;
  final String? categoryId;
  final List<ExerciseEquipment> equipment;

  /// The Focuses the exercise belongs to. Null on an update leaves the
  /// stored Focuses as they are, so an editor that does not show them cannot
  /// clear them; on a create it means none.
  final List<String>? focusIds;
  final String? notes;

  ExerciseLoadMode get effectiveLoadMode {
    if (!type.hasDimension(DimensionId.load)) {
      return ExerciseLoadMode.added;
    }
    return loadMode;
  }

  RecordProfile get effectiveRecordProfile {
    return recordProfile ??
        defaultRecordProfileFor(
          type: type,
          loadMode: effectiveLoadMode,
        );
  }
}

class ExerciseCategoryDraft {
  const ExerciseCategoryDraft({
    required this.name,
    this.colorHex,
  });

  final String name;
  final String? colorHex;
}

class WorkoutSessionDraft {
  const WorkoutSessionDraft({
    required this.startedAt,
    required this.timezone,
    this.localDate,
    this.endedAt,
    this.comment,
    this.focusId,
  });

  final DateTime startedAt;
  final String timezone;
  final TrainingDayDate? localDate;
  final DateTime? endedAt;
  final String? comment;
  final String? focusId;
}

class WorkoutExerciseDraft {
  const WorkoutExerciseDraft({
    required this.workoutId,
    required this.exerciseId,
  });

  final String workoutId;
  final String exerciseId;
}

class ExerciseGroupDraft {
  ExerciseGroupDraft({
    required this.workoutId,
    required this.name,
    required this.colorHex,
    required Iterable<String> workoutExerciseIds,
  }) : workoutExerciseIds = List<String>.unmodifiable(workoutExerciseIds);

  final String workoutId;
  final String name;
  final String colorHex;
  final List<String> workoutExerciseIds;
}

class LoggedSetDraft {
  const LoggedSetDraft({
    this.workoutId,
    required this.exerciseId,
    required this.position,
    required this.values,
    this.plannedRestAfter,
    this.performedAt,
    this.isCompleted = false,
    this.comment,
    this.side,
    this.rpe,
  });

  final String? workoutId;
  final String exerciseId;
  final int position;
  final LoggedSet values;
  final Duration? plannedRestAfter;
  final DateTime? performedAt;
  final bool isCompleted;
  final String? comment;
  final SetSide? side;
  final double? rpe;

  LoggedSetDraft copyWith({
    String? workoutId,
    String? exerciseId,
    int? position,
    LoggedSet? values,
    Duration? plannedRestAfter,
    DateTime? performedAt,
    bool? isCompleted,
    String? comment,
    SetSide? side,
    double? rpe,
  }) {
    return LoggedSetDraft(
      workoutId: workoutId ?? this.workoutId,
      exerciseId: exerciseId ?? this.exerciseId,
      position: position ?? this.position,
      values: values ?? this.values,
      plannedRestAfter: plannedRestAfter ?? this.plannedRestAfter,
      performedAt: performedAt ?? this.performedAt,
      isCompleted: isCompleted ?? this.isCompleted,
      comment: comment ?? this.comment,
      side: side ?? this.side,
      rpe: rpe ?? this.rpe,
    );
  }
}

/// What the Training Screen's Log set writes: the form, for one Exercise of
/// one Workout.
class LogSetRequest {
  const LogSetRequest({
    required this.workoutId,
    required this.exerciseId,
    this.currentSetId,
    required this.values,
    this.comment,
    this.side,
    this.rpe,
    required this.restChanged,
    this.rest,
  });

  final String workoutId;
  final String exerciseId;

  /// The Current Set the form filled, or null to create a new Performed Set.
  final String? currentSetId;
  final LoggedSet values;
  final String? comment;
  final SetSide? side;
  final double? rpe;

  /// Whether the user changed Rest after since the form last loaded; only a
  /// changed rest is written as `plannedRestAfter` and carried forward.
  final bool restChanged;

  /// The form's rest; written only when [restChanged].
  final Duration? rest;
}

class LogSetResult {
  const LogSetResult({
    required this.setId,
    required this.carriedCount,
    required this.alreadyLogged,
  });

  final String setId;

  /// How many later Planned Sets carry-forward rewrote.
  final int carriedCount;

  /// The Current Set was already complete, deleted or gone (a second tap, or
  /// another device logged it), so nothing was written.
  final bool alreadyLogged;
}

class WorkoutPlanExerciseDraft {
  WorkoutPlanExerciseDraft({
    required this.exerciseId,
    required Iterable<WorkoutPlanSetDraft> sets,
  }) : sets = List<WorkoutPlanSetDraft>.unmodifiable(sets);

  final String exerciseId;
  final List<WorkoutPlanSetDraft> sets;
}

class WorkoutPlanSetDraft {
  const WorkoutPlanSetDraft({
    required this.values,
    this.plannedRestAfter,
  });

  final LoggedSet values;
  final Duration? plannedRestAfter;
}

class RestTimerDraft {
  const RestTimerDraft({
    required this.workoutId,
    this.sourceSetId,
    required this.duration,
    this.alertVolume = RestTimerRepository.defaultAlertVolume,
  });

  final String? workoutId;
  final String? sourceSetId;
  final Duration duration;
  final double alertVolume;
}

class AutoFinishedWorkoutRecord {
  const AutoFinishedWorkoutRecord({
    required this.workoutId,
    required this.lastInteractionAt,
    required this.endedAt,
  });

  final String workoutId;
  final DateTime lastInteractionAt;
  final DateTime endedAt;
}

class ExerciseGroupRecord {
  ExerciseGroupRecord({
    required this.id,
    required this.workoutId,
    required this.name,
    required this.colorHex,
    required this.position,
    required Iterable<ExerciseGroupMemberRecord> members,
    required this.updatedAt,
    this.deletedAt,
  }) : members = List<ExerciseGroupMemberRecord>.unmodifiable(members);

  final String id;
  final String workoutId;
  final String name;
  final String colorHex;
  final int position;
  final List<ExerciseGroupMemberRecord> members;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  List<String> get workoutExerciseIds {
    return members.map((member) => member.workoutExerciseId).toList(
          growable: false,
        );
  }
}

class ExerciseGroupMemberRecord {
  const ExerciseGroupMemberRecord({
    required this.id,
    required this.groupId,
    required this.workoutExerciseId,
    required this.position,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String groupId;
  final String workoutExerciseId;
  final int position;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

class RestTimerRecord {
  const RestTimerRecord({
    required this.id,
    required this.workoutId,
    required this.sourceSetId,
    required this.startedAt,
    required this.deadlineAt,
    required this.duration,
    required this.alertVolume,
    required this.status,
    required this.updatedAt,
    this.alertFiredAt,
    this.prepareAlertFiredAt,
    this.deletedAt,
  });

  final String id;
  final String? workoutId;
  final String? sourceSetId;
  final DateTime startedAt;
  final DateTime deadlineAt;
  final Duration duration;
  final double alertVolume;
  final RestTimerStatus status;
  final DateTime? alertFiredAt;
  final DateTime? prepareAlertFiredAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  Duration remainingAt(DateTime now) {
    final remaining = deadlineAt.difference(now.toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool isExpiredAt(DateTime now) => remainingAt(now) == Duration.zero;
}

final class _RoutineUndoScope {
  _RoutineUndoScope({
    required Set<String> routineIds,
    required Set<String> cadenceChangedRoutineIds,
    required Map<String, Set<String>> entryIdsByRoutine,
  })  : routineIds = Set<String>.unmodifiable(routineIds),
        cadenceChangedRoutineIds =
            Set<String>.unmodifiable(cadenceChangedRoutineIds),
        entryIdsByRoutine = Map<String, Set<String>>.unmodifiable(
          entryIdsByRoutine.map(
            (routineId, entryIds) => MapEntry(
              routineId,
              Set<String>.unmodifiable(entryIds),
            ),
          ),
        );

  final Set<String> routineIds;
  final Set<String> cadenceChangedRoutineIds;
  final Map<String, Set<String>> entryIdsByRoutine;
}

final class ActivityLogEntry {
  ActivityLogEntry({
    required this.id,
    required this.actor,
    required this.batchId,
    required this.entityTable,
    required this.entityId,
    required this.occurredAt,
    required this.updatedAt,
    Map<String, Object?>? beforeImage,
    Map<String, Object?>? afterImage,
    this.deletedAt,
  })  : beforeImage = _immutableActivityLogImage(beforeImage),
        afterImage = _immutableActivityLogImage(afterImage);

  final String id;
  final String actor;
  final String batchId;
  final String entityTable;
  final String entityId;
  final Map<String, Object?>? beforeImage;
  final Map<String, Object?>? afterImage;
  final DateTime occurredAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

Map<String, Object?>? _immutableActivityLogImage(
  Map<String, Object?>? image,
) {
  if (image == null) {
    return null;
  }
  return Map<String, Object?>.unmodifiable(
    image.map(
      (key, value) => MapEntry(key, _immutableActivityLogValue(value)),
    ),
  );
}

Object? _immutableActivityLogValue(Object? value) {
  if (value is Map<String, Object?>) {
    return _immutableActivityLogImage(value);
  }
  if (value is List) {
    return List<Object?>.unmodifiable(
      value.map(_immutableActivityLogValue),
    );
  }
  return value;
}

enum MeasurementUnit {
  kilogram,
  pound,
  centimeter,
  inch,
  percent;
}

enum MeasurementGoalType {
  increase,
  decrease,
  target;
}

enum MetricValueShape {
  scalar,
  structured,
  series;
}

enum MetricGroup {
  bodyComposition,
  monitoring,
  custom;
}

enum MetricGoalType {
  increase,
  decrease,
  target;
}

enum MetricReadingProvenance {
  manual,
  integration,
  agent;
}

class MeasurementDraft {
  const MeasurementDraft({
    required this.name,
    required this.unit,
    required this.goalType,
    required this.enabled,
    this.sortOrder,
    this.targetValue,
  });

  final String name;
  final MeasurementUnit unit;
  final MeasurementGoalType goalType;
  final double? targetValue;
  final bool enabled;
  final int? sortOrder;

  MeasurementDraft copyWith({
    String? name,
    MeasurementUnit? unit,
    MeasurementGoalType? goalType,
    double? targetValue,
    bool? enabled,
    int? sortOrder,
  }) {
    return MeasurementDraft(
      name: name ?? this.name,
      unit: unit ?? this.unit,
      goalType: goalType ?? this.goalType,
      targetValue: targetValue ?? this.targetValue,
      enabled: enabled ?? this.enabled,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}

class MeasurementEntryDraft {
  const MeasurementEntryDraft({
    required this.measurementId,
    required this.valueEntered,
    required this.measuredAt,
    this.comment,
  });

  final String measurementId;
  final String valueEntered;
  final DateTime measuredAt;
  final String? comment;
}

class MeasurementRecord {
  const MeasurementRecord({
    required this.id,
    required this.name,
    required this.unit,
    required this.goalType,
    required this.enabled,
    required this.sortOrder,
    required this.updatedAt,
    this.targetValue,
    this.deletedAt,
  });

  final String id;
  final String name;
  final MeasurementUnit unit;
  final MeasurementGoalType goalType;
  final double? targetValue;
  final bool enabled;
  final int sortOrder;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

class MeasurementEntryRecord {
  const MeasurementEntryRecord({
    required this.id,
    required this.measurementId,
    required this.value,
    required this.valueEntered,
    required this.measuredAt,
    required this.updatedAt,
    this.provenance = MetricReadingProvenance.manual,
    this.source = 'manual',
    this.externalId,
    this.comment,
    this.deletedAt,
  });

  final String id;
  final String measurementId;
  final double value;
  final String valueEntered;
  final DateTime measuredAt;
  final MetricReadingProvenance provenance;
  final String source;
  final String? externalId;
  final String? comment;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get canEditInPlace => provenance != MetricReadingProvenance.integration;
}

class MetricDraft {
  const MetricDraft({
    required this.name,
    required this.unit,
    required this.valueShape,
    required this.group,
    required this.enabled,
    required this.pinned,
    this.goalType,
    this.goalTargetValue,
    this.sortOrder,
    this.labTestKey,
  });

  final String name;
  final String unit;
  final MetricValueShape valueShape;
  final MetricGroup group;
  final MetricGoalType? goalType;
  final double? goalTargetValue;
  final bool enabled;
  final bool pinned;
  final int? sortOrder;

  /// Set only when creating a Lab Metric (docs/designs/lab-results.md,
  /// Storage); written once at creation and never changed afterwards.
  final String? labTestKey;

  MetricDraft copyWith({
    String? name,
    String? unit,
    MetricValueShape? valueShape,
    MetricGroup? group,
    MetricGoalType? goalType,
    double? goalTargetValue,
    bool? enabled,
    bool? pinned,
    int? sortOrder,
    String? labTestKey,
  }) {
    return MetricDraft(
      name: name ?? this.name,
      unit: unit ?? this.unit,
      valueShape: valueShape ?? this.valueShape,
      group: group ?? this.group,
      goalType: goalType ?? this.goalType,
      goalTargetValue: goalTargetValue ?? this.goalTargetValue,
      enabled: enabled ?? this.enabled,
      pinned: pinned ?? this.pinned,
      sortOrder: sortOrder ?? this.sortOrder,
      labTestKey: labTestKey ?? this.labTestKey,
    );
  }
}

class ManualMetricReadingDraft {
  const ManualMetricReadingDraft.scalar({
    required this.metricId,
    required this.valueEntered,
    required this.source,
    this.atTime,
    this.windowStartedAt,
    this.windowEndedAt,
    this.externalId,
    this.comment,
    this.lab,
    this.localDateTime,
    this.timezoneOffsetMinutes,
  }) : valueShape = MetricValueShape.scalar;

  final String metricId;
  final MetricValueShape valueShape;
  final String valueEntered;
  final DateTime? atTime;
  final DateTime? windowStartedAt;
  final DateTime? windowEndedAt;
  final String source;
  final String? externalId;
  final String? comment;

  /// The `lab` object of a Lab Result, for a Lab Metric only; the normaliser
  /// rejects it on any other Metric (docs/designs/lab-results.md, Storage).
  final LabFields? lab;

  /// A local time anchor (`YYYY-MM-DDTHH:mm:ss`, no offset). When set, it and
  /// [timezoneOffsetMinutes] replace [atTime] and the window.
  final String? localDateTime;

  /// The offset, in minutes east of UTC, that [localDateTime] is read in.
  final int? timezoneOffsetMinutes;
}

class MetricReadingUpdateDraft {
  const MetricReadingUpdateDraft.scalar({
    required this.metricId,
    required this.valueEntered,
    this.atTime,
    this.windowStartedAt,
    this.windowEndedAt,
    this.comment,
  }) : valueShape = MetricValueShape.scalar;

  final String metricId;
  final MetricValueShape valueShape;
  final String valueEntered;
  final DateTime? atTime;
  final DateTime? windowStartedAt;
  final DateTime? windowEndedAt;
  final String? comment;
}

class IntegrationMetricReadingDraft {
  const IntegrationMetricReadingDraft.scalar({
    required this.metricId,
    required this.valueEntered,
    required this.source,
    required this.externalId,
    this.atTime,
    this.windowStartedAt,
    this.windowEndedAt,
    this.comment,
  }) : valueShape = MetricValueShape.scalar;

  final String metricId;
  final MetricValueShape valueShape;
  final String valueEntered;
  final DateTime? atTime;
  final DateTime? windowStartedAt;
  final DateTime? windowEndedAt;
  final String source;
  final String externalId;
  final String? comment;
}

class MetricRecord {
  const MetricRecord({
    required this.id,
    required this.name,
    required this.unit,
    required this.valueShape,
    required this.group,
    required this.enabled,
    required this.pinned,
    required this.sortOrder,
    required this.updatedAt,
    this.goalType,
    this.goalTargetValue,
    this.labTestKey,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String unit;
  final MetricValueShape valueShape;
  final MetricGroup group;
  final MetricGoalType? goalType;
  final double? goalTargetValue;
  final bool enabled;
  final bool pinned;
  final int sortOrder;

  /// The Lab Test this Metric holds results for, or null for every Metric
  /// that is not a Lab Metric (docs/designs/lab-results.md, Storage).
  final String? labTestKey;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

/// A lightweight active `Metric` picker/read option. This intentionally carries
/// only the identity an outcome picker needs; units, groups, goals, enabled
/// state, and lifecycle timestamps are detail/series concerns.
class MetricOptionRecord {
  const MetricOptionRecord({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;
}

class MetricReadingRecord {
  const MetricReadingRecord({
    required this.id,
    required this.metricId,
    required this.valueJson,
    required this.provenance,
    required this.source,
    required this.updatedAt,
    this.scalarValue,
    this.scalarEntered,
    this.atTime,
    this.windowStartedAt,
    this.windowEndedAt,
    this.externalId,
    this.comment,
    this.deletedAt,
  });

  final String id;
  final String metricId;
  final String valueJson;
  final double? scalarValue;
  final String? scalarEntered;
  final DateTime? atTime;
  final DateTime? windowStartedAt;
  final DateTime? windowEndedAt;
  final MetricReadingProvenance provenance;
  final String source;
  final String? externalId;
  final String? comment;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

class MetricSummary {
  const MetricSummary({
    required this.metric,
    this.latestReading,
    this.previousReading,
  });

  final MetricRecord metric;
  final MetricReadingRecord? latestReading;
  final MetricReadingRecord? previousReading;

  double? get trendDelta {
    final latestValue = latestReading?.scalarValue;
    final previousValue = previousReading?.scalarValue;
    if (latestValue == null || previousValue == null) {
      return null;
    }
    return latestValue - previousValue;
  }
}

class MonitoringMetricSummary {
  const MonitoringMetricSummary({
    required this.metric,
    required this.latestReading,
    this.previousReading,
  });

  final MetricRecord metric;
  final MetricReadingRecord latestReading;
  final MetricReadingRecord? previousReading;

  double? get trendDelta {
    final latestValue = latestReading.scalarValue;
    final previousValue = previousReading?.scalarValue;
    if (latestValue == null || previousValue == null) {
      return null;
    }
    return latestValue - previousValue;
  }
}

/// A read-only `Metric` series: the metric and its ordered active `Reading`s.
///
/// This is the stored, provenance-stamped Metric family the trends
/// surface renders **alongside** the derived nutrition analytics. It is read
/// from the Metric store only; it is never written to from nutrition data and
/// the two families are never merged into one series store ("join, never
/// merge", NUTRITION.md §2).
class MetricSeriesData {
  MetricSeriesData({
    required this.metric,
    required Iterable<MetricReadingRecord> readings,
  }) : readings = List<MetricReadingRecord>.unmodifiable(readings);

  final MetricRecord metric;
  final List<MetricReadingRecord> readings;
}

class _NormalizedMetricReadingValues {
  const _NormalizedMetricReadingValues({
    required this.valueJson,
    required this.scalarValue,
    required this.scalarEntered,
    this.atTime,
    this.windowStartedAt,
    this.windowEndedAt,
    this.comment,
  });

  final String valueJson;

  /// Null for a Lab Metric's Limit Result (docs/designs/lab-results.md,
  /// Storage).
  final double? scalarValue;
  final String scalarEntered;
  final DateTime? atTime;
  final DateTime? windowStartedAt;
  final DateTime? windowEndedAt;
  final String? comment;
}

class _NormalizedMetricReadingDraft extends _NormalizedMetricReadingValues {
  _NormalizedMetricReadingDraft({
    required _NormalizedMetricReadingValues values,
    required this.source,
    this.externalId,
  }) : super(
          valueJson: values.valueJson,
          scalarValue: values.scalarValue,
          scalarEntered: values.scalarEntered,
          atTime: values.atTime,
          windowStartedAt: values.windowStartedAt,
          windowEndedAt: values.windowEndedAt,
          comment: values.comment,
        );

  final String source;
  final String? externalId;
}

class MeasurementTrackSummary {
  const MeasurementTrackSummary({
    required this.measurement,
    this.latestEntry,
    this.previousEntry,
  });

  final MeasurementRecord measurement;
  final MeasurementEntryRecord? latestEntry;
  final MeasurementEntryRecord? previousEntry;
}

class MeasurementHistoryEntry {
  const MeasurementHistoryEntry({
    required this.measurement,
    required this.entry,
    this.previousEntry,
  });

  final MeasurementRecord measurement;
  final MeasurementEntryRecord entry;
  final MeasurementEntryRecord? previousEntry;
}

class ActivityLogUndoResult {
  ActivityLogUndoResult({
    required this.originalBatchId,
    required this.undoBatchId,
    required Iterable<ActivityLogEntry> appliedEntries,
    required Iterable<ActivityLogUndoConflict> conflicts,
  })  : appliedEntries = List<ActivityLogEntry>.unmodifiable(appliedEntries),
        conflicts = List<ActivityLogUndoConflict>.unmodifiable(conflicts);

  final String originalBatchId;
  final String? undoBatchId;
  final List<ActivityLogEntry> appliedEntries;
  final List<ActivityLogUndoConflict> conflicts;

  bool get hasConflicts => conflicts.isNotEmpty;
}

class ActivityLogUndoConflict {
  const ActivityLogUndoConflict({
    required this.entryId,
    required this.entityTable,
    required this.entityId,
    required this.reason,
    required this.expectedImage,
    required this.currentImage,
  });

  final String entryId;
  final String entityTable;
  final String entityId;
  final ActivityLogUndoConflictReason reason;
  final Map<String, Object?>? expectedImage;
  final Map<String, Object?>? currentImage;
}

enum ActivityLogUndoConflictReason {
  stale,
  missing,
  unsupported,

  /// The Batch created a Meal that now holds an active Food Entry created by
  /// a different Batch (another local Batch or a sync pull). Undo stays
  /// all-or-nothing, so it is refused rather than orphaning that entry
  /// (meal-logging.md §7, Alternative G).
  dependent,

  /// Undoing the Batch would bring back a Purpose name another active Purpose
  /// now holds (compound-purposes.md, D8).
  duplicatePurposeName,
}

class LogWorkoutResult {
  const LogWorkoutResult({
    required this.batchId,
    required this.workoutSessionId,
    required this.loggedSetId,
  });

  final String batchId;
  final String workoutSessionId;
  final String loggedSetId;
}

class WorkoutPlanLogResult {
  WorkoutPlanLogResult({
    required this.batchId,
    required this.workoutId,
    required Iterable<String> workoutExerciseIds,
    required Iterable<String> loggedSetIds,
  })  : workoutExerciseIds = List<String>.unmodifiable(workoutExerciseIds),
        loggedSetIds = List<String>.unmodifiable(loggedSetIds);

  final String batchId;
  final String workoutId;
  final List<String> workoutExerciseIds;
  final List<String> loggedSetIds;
}

enum RestTimerStatus {
  running,
  expired,
  canceled,
}

enum CategoryOrdering {
  manual,
  name,
}

class DuplicateExerciseNameException implements Exception {
  const DuplicateExerciseNameException(this.name);

  final String name;

  @override
  String toString() => 'Duplicate user exercise name: $name.';
}

/// [WorkoutExerciseRepository.replace] was asked for an Exercise that is
/// already active in the Workout; nothing was written.
class AlreadyInWorkoutException implements Exception {
  const AlreadyInWorkoutException({
    required this.workoutId,
    required this.exerciseId,
  });

  final String workoutId;
  final String exerciseId;

  @override
  String toString() => 'Exercise $exerciseId is already in workout $workoutId.';
}

class DuplicateExerciseCategoryNameException implements Exception {
  const DuplicateExerciseCategoryNameException(this.name);

  final String name;

  @override
  String toString() => 'Duplicate exercise category name: $name.';
}

class DuplicateUserFoodNameException implements Exception {
  const DuplicateUserFoodNameException(this.name);

  final String name;

  @override
  String toString() => 'Duplicate User Food name: $name.';
}

class DuplicateMealTypeNameException implements Exception {
  const DuplicateMealTypeNameException(this.name);

  final String name;

  @override
  String toString() => 'Duplicate Meal Type name: $name.';
}

class CategoryHasActiveExercisesException implements Exception {
  const CategoryHasActiveExercisesException({
    required this.categoryId,
    required this.activeExerciseCount,
  });

  final String categoryId;
  final int activeExerciseCount;

  @override
  String toString() {
    return 'Category $categoryId has $activeExerciseCount active exercises.';
  }
}

class _DefaultMealTypeSeed {
  const _DefaultMealTypeSeed({
    required this.id,
    required this.name,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final int sortOrder;
}

class _DimensionColumns {
  const _DimensionColumns({
    this.value,
    this.unit,
    this.entered,
  });

  final double? value;
  final String? unit;
  final String? entered;
}

class _LoggedSetColumns {
  const _LoggedSetColumns({
    required this.load,
    required this.reps,
    required this.duration,
    required this.distance,
  });

  final _DimensionColumns load;
  final _DimensionColumns reps;
  final _DimensionColumns duration;
  final _DimensionColumns distance;
}

ExerciseCategoryRecord _exerciseCategoryFromRow(ExerciseCategoryRow row) {
  return ExerciseCategoryRecord(
    id: row.id,
    name: row.name,
    sortOrder: row.sortOrder,
    colorHex: row.colorHex,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

ExerciseRecord _exerciseFromRow(ExerciseRow row) {
  return ExerciseRecord(
    id: row.id,
    origin: ExerciseLibraryOrigin.values.byName(row.libraryOrigin),
    name: row.name,
    type: _decodeDimensions(row.dimensionIds),
    defaultLoadUnit: TrainingUnit.values.byName(row.defaultLoadUnit),
    loadMode: ExerciseLoadMode.values.byName(row.loadMode),
    recordProfile: RecordProfile.values.byName(row.recordProfile),
    isUnilateral: row.isUnilateral,
    usesRpe: row.usesRpe,
    categoryId: row.categoryId,
    equipment: _decodeEquipment(row.equipmentIds),
    focusIds: _decodeFocusIds(row.focusIds),
    notes: row.notes,
    isFavorite: row.isFavorite,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

WorkoutSessionRecord _workoutSessionFromRow(WorkoutSessionRow row) {
  return WorkoutSessionRecord(
    id: row.id,
    startedAt: row.startedAt.toUtc(),
    timezone: row.timezone,
    localDate: TrainingDayDate.parse(row.localDate),
    endedAt: row.endedAt?.toUtc(),
    comment: row.comment,
    focusId: row.focusId,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

MealRecord _mealFromRow(MealRow row) {
  return MealRecord(
    id: row.id,
    mealType: row.mealType,
    startedAt: row.startedAt.toUtc(),
    timezone: row.timezone,
    localDate: NutritionDayDate.parse(row.localDate),
    timezoneOffsetMinutes: row.timezoneOffsetMinutes,
    timePrecision: MealTimePrecision.fromStorage(row.timePrecision),
    endedAt: row.endedAt?.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

/// The Nutrition Day of [instant] at the frozen [offsetMinutes] (the device
/// zone for null), through `localDateAtOffset`, the single rule that writes
/// `meals.local_date` (docs/designs/meal-logging.md §1).
NutritionDayDate _nutritionDayDateAtOffset(
  DateTime instant,
  int? offsetMinutes,
) {
  final date = localDateAtOffset(instant, offsetMinutes);
  return NutritionDayDate(year: date.year, month: date.month, day: date.day);
}

/// The device zone's label and UTC offset at [instant] itself, not at the
/// moment of the write: what a Meal freezes when nothing else names its zone
/// (docs/designs/meal-logging.md §1).
({String label, int offsetMinutes}) _deviceZoneAt(DateTime instant) {
  final local = instant.toLocal();
  return (
    label: local.timeZoneName,
    offsetMinutes: local.timeZoneOffset.inMinutes,
  );
}

UserFoodRecord _userFoodFromRow(FoodRow row) {
  final recipeIngredients = _recipeIngredientsFromJsonString(
    row.recipeIngredientsJson,
  );
  final recipeServingCount = row.recipeServingCount;
  final recipeNutrition =
      recipeServingCount == null || recipeIngredients.isEmpty
          ? null
          : deriveRecipeNutrition(
              ingredients: recipeIngredients,
              servingCount: recipeServingCount,
            );
  return UserFoodRecord(
    id: row.id,
    name: row.name,
    foodSource: FoodSource.values.byName(row.foodSource),
    nutrientsPer100: recipeNutrition?.nutrientsPer100 ??
        NutrientVector.fromJsonString(row.nutrientValuesJson),
    isLiquid: recipeNutrition == null ? row.isLiquid : false,
    servingLabel: recipeNutrition == null ? row.servingLabel : 'serving',
    servingSize: recipeNutrition?.servingSize ?? row.servingSize,
    packageSize: recipeNutrition == null ? row.packageSize : null,
    recipeIngredients: recipeIngredients,
    recipeServingCount: recipeServingCount,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

MealTypeRecord _mealTypeFromRow(MealTypeRow row) {
  return MealTypeRecord(
    id: row.id,
    name: row.name,
    sortOrder: row.sortOrder,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

NutritionGoalRecord _nutritionGoalFromRow(NutritionGoalRow row) {
  return NutritionGoalRecord(
    id: row.id,
    target: NutritionGoalTarget(
      nutrient: NutrientId.byStorageKey(row.nutrientId),
      value: row.targetValue,
      entered: row.targetEntered,
      unit: NutrientUnit.values.byName(row.unit),
    ),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

FoodEntryRecord _foodEntryFromRow(FoodEntryRow row) {
  return FoodEntryRecord(
    id: row.id,
    mealId: row.mealId,
    kind: FoodEntryKind.values.byName(row.entryKind),
    position: row.position,
    name: row.name,
    nutrients: NutrientVector.fromJsonString(row.nutrientValuesJson),
    foodId: row.foodId,
    portion: row.portionJson == null
        ? null
        : Portion.fromJsonString(row.portionJson!),
    foodSource: row.foodSource == null
        ? null
        : FoodSource.values.byName(row.foodSource!),
    isLiquid: row.isLiquid,
    servingLabel: row.servingLabel,
    servingSize: row.servingSize,
    packageSize: row.packageSize,
    importSource: row.importSource,
    importExternalId: row.importExternalId,
    importProvider: row.importProvider,
    reviewFlags: NutritionReviewFlag.decode(row.reviewFlagsJson),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

bool _isRecipeRow(FoodRow row) {
  return row.recipeServingCount != null || row.recipeIngredientsJson != null;
}

List<String> _foodSearchTerms(String query) {
  return query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList(growable: false);
}

String _escapeSqlLikeTerm(String term) {
  return term
      .replaceAll('\\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

List<RecipeIngredient> _recipeIngredientsFromJsonString(String? value) {
  if (value == null) {
    return const <RecipeIngredient>[];
  }
  final decoded = jsonDecode(value);
  if (decoded is! List<Object?>) {
    throw FormatException('Expected Recipe ingredient list.', value);
  }
  return List<RecipeIngredient>.unmodifiable(
    decoded.map((item) {
      if (item is! Map) {
        throw FormatException('Expected Recipe ingredient object.', item);
      }
      return RecipeIngredient.fromJson(Map<String, Object?>.from(item));
    }),
  );
}

String _recipeIngredientsToJsonString(List<RecipeIngredient> ingredients) {
  return jsonEncode(
    ingredients
        .map((ingredient) => ingredient.toJson())
        .toList(growable: false),
  );
}

NutritionDayRecord _nutritionDayFromRows(
  NutritionDayDate localDate,
  List<MealRow> mealRows,
  List<FoodEntryRow> entryRows,
  List<MealTypeRow> mealTypeRows,
) {
  return assembleNutritionDay(
    localDate: localDate,
    meals: mealRows.map(_mealFromRow).toList(growable: false),
    entries: entryRows.map(_foodEntryFromRow).toList(growable: false),
    mealTypes: mealTypeRows.map(_mealTypeFromRow).toList(growable: false),
  );
}

List<NutritionDayRecord> _nutritionDaysInRangeFromRows(
  NutritionDayRange range,
  List<MealRow> mealRows,
  List<FoodEntryRow> entryRows,
  List<MealTypeRow> mealTypeRows,
) {
  return assembleNutritionDaysInRange(
    range: range,
    meals: mealRows.map(_mealFromRow).toList(growable: false),
    entries: entryRows.map(_foodEntryFromRow).toList(growable: false),
    mealTypes: mealTypeRows.map(_mealTypeFromRow).toList(growable: false),
  );
}

bool _sameListBy<T>(
  List<T>? left,
  List<T> right,
  bool Function(T left, T right) equals,
) {
  if (left == null || left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (!equals(left[index], right[index])) {
      return false;
    }
  }
  return true;
}

bool _sameStringSet(Set<String> left, Set<String> right) {
  return left.length == right.length && left.containsAll(right);
}

bool _sameRowList<T>(List<T>? left, List<T> right) {
  if (left == null || left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

WorkoutExerciseRecord _workoutExerciseFromRow(WorkoutExerciseRow row) {
  return WorkoutExerciseRecord(
    id: row.id,
    workoutId: row.workoutId,
    exerciseId: row.exerciseId,
    position: row.position,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

ExerciseGroupRecord _exerciseGroupFromRow(
  ExerciseGroupRow row,
  List<ExerciseGroupMemberRow> memberRows,
) {
  final sortedMembers = List<ExerciseGroupMemberRow>.of(memberRows)
    ..sort((left, right) => left.position.compareTo(right.position));
  return ExerciseGroupRecord(
    id: row.id,
    workoutId: row.workoutId,
    name: row.name,
    colorHex: row.colorHex,
    position: row.position,
    members: List<ExerciseGroupMemberRecord>.unmodifiable(
      sortedMembers.map(_exerciseGroupMemberFromRow),
    ),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

List<ExerciseGroupRecord> _exerciseGroupsFromRows(
  List<ExerciseGroupRow> rows,
  List<ExerciseGroupMemberRow> memberRows,
) {
  final membersByGroupId = <String, List<ExerciseGroupMemberRow>>{};
  for (final member in memberRows) {
    membersByGroupId
        .putIfAbsent(member.groupId, () => <ExerciseGroupMemberRow>[])
        .add(member);
  }

  return rows
      .map(
        (row) => _exerciseGroupFromRow(
          row,
          membersByGroupId[row.id] ?? const <ExerciseGroupMemberRow>[],
        ),
      )
      .toList(growable: false);
}

ExerciseGroupMemberRecord _exerciseGroupMemberFromRow(
  ExerciseGroupMemberRow row,
) {
  return ExerciseGroupMemberRecord(
    id: row.id,
    groupId: row.groupId,
    workoutExerciseId: row.workoutExerciseId,
    position: row.position,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

LoggedSetRecord _loggedSetFromRow(LoggedSetRow row) {
  return LoggedSetRecord(
    id: row.id,
    workoutId: row.workoutId,
    exerciseId: row.exerciseId,
    position: row.position,
    values: _loggedSetValuesFromRow(row),
    plannedRestAfter: row.plannedRestAfter == null
        ? null
        : Duration(seconds: row.plannedRestAfter!),
    performedAt: row.performedAt?.toUtc(),
    isCompleted: row.isCompleted,
    updatedAt: row.updatedAt.toUtc(),
    comment: row.comment,
    side: row.side == null ? null : SetSide.values.byName(row.side!),
    rpe: row.rpe,
    deletedAt: row.deletedAt?.toUtc(),
  );
}

RestTimerRecord _restTimerFromRow(RestTimerRow row) {
  return RestTimerRecord(
    id: row.id,
    workoutId: row.workoutId,
    sourceSetId: row.sourceSetId,
    startedAt: row.startedAt.toUtc(),
    deadlineAt: row.deadlineAt.toUtc(),
    duration: Duration(seconds: row.durationSeconds),
    alertVolume: row.alertVolume,
    status: RestTimerStatus.values.byName(row.status),
    alertFiredAt: row.alertFiredAt?.toUtc(),
    prepareAlertFiredAt: row.prepareAlertFiredAt?.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

ActivityLogEntry _activityLogEntryFromRow(ActivityLogRow row) {
  return ActivityLogEntry(
    id: row.id,
    actor: row.actor,
    batchId: row.batchId,
    entityTable: row.entityTable,
    entityId: row.entityId,
    beforeImage: _decodeImage(row.beforeImage),
    afterImage: _decodeImage(row.afterImage),
    occurredAt: row.occurredAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

MetricRecord _metricRecordFromRow(MetricRow row) {
  return MetricRecord(
    id: row.id,
    name: row.name,
    unit: row.unit,
    valueShape: MetricValueShape.values.byName(row.valueShape),
    group: MetricGroup.values.byName(row.metricGroup),
    goalType: row.goalType == null
        ? null
        : MetricGoalType.values.byName(row.goalType!),
    goalTargetValue: row.goalTargetValue,
    enabled: row.enabled,
    pinned: row.pinned,
    sortOrder: row.sortOrder,
    labTestKey: row.labTestKey,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

MetricReadingRecord _metricReadingRecordFromRow(MetricReadingRow row) {
  return MetricReadingRecord(
    id: row.id,
    metricId: row.metricId,
    valueJson: row.valueJson,
    scalarValue: row.scalarValue,
    scalarEntered: row.scalarEntered,
    atTime: row.atTime?.toUtc(),
    windowStartedAt: row.windowStartedAt?.toUtc(),
    windowEndedAt: row.windowEndedAt?.toUtc(),
    provenance: MetricReadingProvenance.values.byName(row.provenance),
    source: row.source,
    externalId: row.externalId,
    comment: row.comment,
    updatedAt: row.updatedAt.toUtc(),
    deletedAt: row.deletedAt?.toUtc(),
  );
}

Map<String, Object?> _exerciseImage(ExerciseRow row) {
  return <String, Object?>{
    'id': row.id,
    'library_origin': row.libraryOrigin,
    'name': row.name,
    'dimension_ids': row.dimensionIds,
    'default_load_unit': row.defaultLoadUnit,
    'load_mode': row.loadMode,
    'record_profile': row.recordProfile,
    'is_favorite': row.isFavorite,
    'is_unilateral': row.isUnilateral,
    'uses_rpe': row.usesRpe,
    'category_id': row.categoryId,
    'equipment_ids': row.equipmentIds,
    'focus_ids': row.focusIds,
    'notes': row.notes,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _measurementImage(MeasurementRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'unit': row.unit,
    'goal_type': row.goalType,
    'target_value': row.targetValue,
    'enabled': row.enabled,
    'sort_order': row.sortOrder,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _measurementEntryImage(MeasurementEntryRow row) {
  return <String, Object?>{
    'id': row.id,
    'measurement_id': row.measurementId,
    'value': row.value,
    'value_entered': row.valueEntered,
    'measured_at': _iso(row.measuredAt),
    'comment': row.comment,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _metricImage(MetricRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'unit': row.unit,
    'value_shape': row.valueShape,
    'metric_group': row.metricGroup,
    'goal_type': row.goalType,
    'goal_target_value': row.goalTargetValue,
    'enabled': row.enabled,
    'pinned': row.pinned,
    'sort_order': row.sortOrder,
    'lab_test_key': row.labTestKey,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _metricReadingImage(MetricReadingRow row) {
  return <String, Object?>{
    'id': row.id,
    'metric_id': row.metricId,
    'value_json': row.valueJson,
    'scalar_value': row.scalarValue,
    'scalar_entered': row.scalarEntered,
    'at_time': row.atTime == null ? null : _iso(row.atTime!),
    'window_started_at':
        row.windowStartedAt == null ? null : _iso(row.windowStartedAt!),
    'window_ended_at':
        row.windowEndedAt == null ? null : _iso(row.windowEndedAt!),
    'provenance': row.provenance,
    'source': row.source,
    'external_id': row.externalId,
    'comment': row.comment,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _exerciseCategoryImage(ExerciseCategoryRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'sort_order': row.sortOrder,
    'color_hex': row.colorHex,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _workoutSessionImage(WorkoutSessionRow row) {
  return <String, Object?>{
    'id': row.id,
    'started_at': _iso(row.startedAt),
    'timezone': row.timezone,
    'local_date': row.localDate,
    'ended_at': row.endedAt == null ? null : _iso(row.endedAt!),
    'comment': row.comment,
    'focus_id': row.focusId,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _mealImage(MealRow row) {
  return <String, Object?>{
    'id': row.id,
    'meal_type': row.mealType,
    'started_at': _iso(row.startedAt),
    'timezone': row.timezone,
    'local_date': row.localDate,
    'timezone_offset_minutes': row.timezoneOffsetMinutes,
    'time_precision': row.timePrecision,
    'ended_at': row.endedAt == null ? null : _iso(row.endedAt!),
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _mealTypeImage(MealTypeRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'sort_order': row.sortOrder,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _nutritionGoalImage(NutritionGoalRow row) {
  return <String, Object?>{
    'id': row.id,
    'nutrient_id': row.nutrientId,
    'target_value': row.targetValue,
    'target_entered': row.targetEntered,
    'unit': row.unit,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

AccountSettings _accountSettingsFromRow(UserSettingsRow row) {
  return AccountSettings(
    themePreference: row.themePreference,
    unitSystem: row.unitSystem,
    weekStartDay: row.weekStartDay,
    defaultWeightIncrement: row.defaultWeightIncrement,
    homeScreenDisplay: row.homeScreenDisplay,
    prTrackingEnabled: row.prTrackingEnabled,
    markSetsCompleteByDefault: row.markSetsCompleteByDefault,
    autoSelectNextSet: row.autoSelectNextSet,
  );
}

Map<String, Object?> _userSettingsImage(UserSettingsRow row) {
  return <String, Object?>{
    'id': row.id,
    'theme_preference': row.themePreference,
    'unit_system': row.unitSystem,
    'week_start_day': row.weekStartDay,
    'default_weight_increment': row.defaultWeightIncrement,
    'home_screen_display': row.homeScreenDisplay,
    'pr_tracking_enabled': row.prTrackingEnabled,
    'mark_sets_complete_by_default': row.markSetsCompleteByDefault,
    'auto_select_next_set': row.autoSelectNextSet,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

UserSettingsCompanion _userSettingsCompanionFromImage(
  Map<String, Object?> image,
) {
  return UserSettingsCompanion(
    themePreference: Value<String>(
      _activityRequiredString(image, 'theme_preference'),
    ),
    unitSystem: Value<String>(_activityRequiredString(image, 'unit_system')),
    weekStartDay: Value<String>(
      _activityRequiredString(image, 'week_start_day'),
    ),
    defaultWeightIncrement: Value<double>(
      _activityRequiredDouble(image, 'default_weight_increment'),
    ),
    homeScreenDisplay: Value<String>(
      _activityRequiredString(image, 'home_screen_display'),
    ),
    prTrackingEnabled: Value<bool>(
      _activityRequiredBool(image, 'pr_tracking_enabled'),
    ),
    markSetsCompleteByDefault: Value<bool>(
      _activityRequiredBool(image, 'mark_sets_complete_by_default'),
    ),
    autoSelectNextSet: Value<bool>(
      _activityRequiredBool(image, 'auto_select_next_set'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

UserSettingsCompanion _userSettingsSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _userSettingsCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

Map<String, Object?> _foodImage(FoodRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'food_source': row.foodSource,
    'nutrient_values_json': row.nutrientValuesJson,
    'is_liquid': row.isLiquid,
    'serving_label': row.servingLabel,
    'serving_size': row.servingSize,
    'package_size': row.packageSize,
    'recipe_ingredients_json': row.recipeIngredientsJson,
    'recipe_serving_count': row.recipeServingCount,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _foodEntryImage(FoodEntryRow row) {
  return <String, Object?>{
    'id': row.id,
    'meal_id': row.mealId,
    'entry_kind': row.entryKind,
    'position': row.position,
    'name': row.name,
    'nutrient_values_json': row.nutrientValuesJson,
    'food_id': row.foodId,
    'portion_json': row.portionJson,
    'food_source': row.foodSource,
    'is_liquid': row.isLiquid,
    'serving_label': row.servingLabel,
    'serving_size': row.servingSize,
    'package_size': row.packageSize,
    'import_source': row.importSource,
    'import_external_id': row.importExternalId,
    'import_provider': row.importProvider,
    'review_flags_json': row.reviewFlagsJson,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _compoundImage(CompoundRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'default_unit': row.defaultUnit,
    'default_route': row.defaultRoute,
    'strength': row.strength,
    'is_favorite': row.isFavorite,
    'purpose_ids': row.purposeIds,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

/// One Schedule Version's stored content: its rule and planned amount.
typedef _StoredScheduleVersion = ({ScheduleRule rule, PlanAmount amount});

/// The member's current Schedule Version among [versions]: the latest
/// `effective_from`, then the larger id (UUIDv7 ids sort by creation time,
/// so that is the latest edit, and every device agrees). [versions] come
/// from [ProtocolsRepository._activeScheduleQuery], which returns them
/// in that order, so it is the last. Null when there is none.
ScheduleRow? _currentScheduleRow(List<ScheduleRow> versions) =>
    versions.lastOrNull;

/// The Schedule Version that applies on [date] (D1), by the shared core's
/// rule; [versions] are in [_currentScheduleRow]'s order. Null when none
/// applies yet.
ScheduleRow? _scheduleRowInEffectOn(
  List<ScheduleRow> versions,
  ProtocolDayDate date,
) =>
    applyingScheduleVersion(
      versions,
      date,
      effectiveFrom: (row) => ProtocolDayDate.parse(row.effectiveFrom),
    );

/// A stored `period` column re-encoded in the codec's key order, so two
/// columns that hold the same period compare equal however they were
/// written; null stays null.
///
/// A default cycle anchor is read as [start], as `planDays` reads it (D4):
/// its stored date is never read, so a column whose default anchor stores
/// another date (an Agent's write, say) still compares equal to the save's
/// period, and an unchanged save leaves the Protocol row alone.
String? _canonicalPeriodColumn(String? column, ProtocolDayDate start) {
  final period = _protocolPeriodFromColumn(column);
  return period == null
      ? null
      : jsonEncode(
          ProtocolPeriod(
            cycle: protocolCycleFromStart(period.cycle, start),
            pauses: period.pauses,
          ).toJson(),
        );
}

ProtocolDayDate? _nullableProtocolDay(String? value) =>
    value == null ? null : ProtocolDayDate.parse(value);

ProtocolPeriod? _protocolPeriodFromColumn(String? value) =>
    value == null ? null : ProtocolPeriod.fromJson(jsonDecode(value));

Map<String, Object?> _doseImage(DoseRow row) {
  return <String, Object?>{
    'id': row.id,
    'compound_id': row.compoundId,
    'compound_name': row.compoundName,
    'compound_strength': row.compoundStrength,
    'amount_value': row.amountValue,
    'amount_entered': row.amountEntered,
    'unit': row.unit,
    'route': row.route,
    'took_at': _iso(row.tookAt),
    'timezone': row.timezone,
    'local_date': row.localDate,
    'timezone_offset_minutes': row.timezoneOffsetMinutes,
    'provenance': row.provenance,
    'protocol_id': row.protocolId,
    'protocol_name': row.protocolName,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

/// The `protocol_skips` sync and Activity Log image (D8): the Data shapes'
/// fields and nothing else, since a Skip carries no amount, note or reason.
Map<String, Object?> _protocolSkipImage(ProtocolSkipRow row) {
  return <String, Object?>{
    'id': row.id,
    'protocol_id': row.protocolId,
    'compound_id': row.compoundId,
    'local_date': row.localDate,
    'planned_local_time': row.plannedLocalTime,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

/// The `protocols` sync and Activity Log image. `period` rides JSON-encoded,
/// exactly as the column stores it, like every other JSON column's image
/// (`equipment_ids`, `recipe_ingredients_json`).
Map<String, Object?> _protocolImage(ProtocolRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'start_local_date': row.startLocalDate,
    'end_local_date': row.endLocalDate,
    'period': row.period,
    'reminders_enabled': row.remindersEnabled,
    'archived_on': row.archivedOn,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _protocolCompoundImage(ProtocolCompoundRow row) {
  return <String, Object?>{
    'id': row.id,
    'protocol_id': row.protocolId,
    'compound_id': row.compoundId,
    'position': row.position,
    'archived_on': row.archivedOn,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

/// One Schedule Version's sync and Activity Log image. `rule` rides
/// JSON-encoded, exactly as the column stores it.
Map<String, Object?> _scheduleImage(ScheduleRow row) {
  return <String, Object?>{
    'id': row.id,
    'protocol_compound_id': row.protocolCompoundId,
    'effective_from': row.effectiveFrom,
    'rule': row.rule,
    'dose_amount_value': row.doseAmountValue,
    'dose_amount_entered': row.doseAmountEntered,
    'dose_unit': row.doseUnit,
    'route': row.route,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _protocolTargetOutcomeImage(
  ProtocolTargetOutcomeRow row,
) {
  return <String, Object?>{
    'id': row.id,
    'protocol_id': row.protocolId,
    'kind': row.kind,
    'metric_id': row.metricId,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _workoutExerciseImage(WorkoutExerciseRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'exercise_id': row.exerciseId,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _exerciseGroupImage(ExerciseGroupRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'name': row.name,
    'color_hex': row.colorHex,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _exerciseGroupMemberImage(ExerciseGroupMemberRow row) {
  return <String, Object?>{
    'id': row.id,
    'group_id': row.groupId,
    'workout_exercise_id': row.workoutExerciseId,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _workoutTemplateImage(WorkoutTemplateRow row) {
  return <String, Object?>{
    'id': row.id,
    'name': row.name,
    'notes': row.notes,
    'focus_id': row.focusId,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _templateExerciseImage(TemplateExerciseRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_template_id': row.workoutTemplateId,
    'exercise_id': row.exerciseId,
    'position': row.position,
    'note': row.note,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _templateGroupImage(TemplateGroupRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_template_id': row.workoutTemplateId,
    'name': row.name,
    'color_hex': row.colorHex,
    'rounds': row.rounds,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _templateGroupMemberImage(TemplateGroupMemberRow row) {
  return <String, Object?>{
    'id': row.id,
    'group_id': row.groupId,
    'template_exercise_id': row.templateExerciseId,
    'position': row.position,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _prescriptionImage(PrescriptionRow row) {
  return <String, Object?>{
    'id': row.id,
    'template_exercise_id': row.templateExerciseId,
    'mode': row.mode,
    'position': row.position,
    'repeat': row.repeat,
    'rest_after': row.restAfter,
    'load_value': row.loadValue,
    'load_unit': row.loadUnit,
    'load_entered': row.loadEntered,
    'reps_value': row.repsValue,
    'reps_unit': row.repsUnit,
    'reps_entered': row.repsEntered,
    'duration_value': row.durationValue,
    'duration_unit': row.durationUnit,
    'duration_entered': row.durationEntered,
    'distance_value': row.distanceValue,
    'distance_unit': row.distanceUnit,
    'distance_entered': row.distanceEntered,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _templateLinkImage(
  TemplateLinkRow row, {
  WorkoutSessionRow? workout,
  List<WorkoutExerciseRow>? workoutExercises,
  List<ExerciseGroupRow>? exerciseGroups,
  List<ExerciseGroupMemberRow>? exerciseGroupMembers,
}) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'workout_template_id': row.workoutTemplateId,
    'routine_id': row.routineId,
    'slot': row.slot,
    if (workout != null) ...<String, Object?>{
      'workout_started_at': _iso(workout.startedAt),
      'workout_timezone': workout.timezone,
      'workout_local_date': workout.localDate,
      'workout_ended_at':
          workout.endedAt == null ? null : _iso(workout.endedAt!),
      'workout_comment': workout.comment,
      'workout_updated_at': _iso(workout.updatedAt),
      'workout_deleted_at':
          workout.deletedAt == null ? null : _iso(workout.deletedAt!),
    },
    if (workoutExercises != null)
      'workout_exercises':
          workoutExercises.map(_workoutExerciseImage).toList(growable: false),
    if (exerciseGroups != null)
      'workout_exercise_groups':
          exerciseGroups.map(_exerciseGroupImage).toList(growable: false),
    if (exerciseGroupMembers != null)
      'workout_exercise_group_members': exerciseGroupMembers
          .map(_exerciseGroupMemberImage)
          .toList(growable: false),
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _loggedSetImage(LoggedSetRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'exercise_id': row.exerciseId,
    'position': row.position,
    'planned_rest_after': row.plannedRestAfter,
    'performed_at': row.performedAt == null ? null : _iso(row.performedAt!),
    'is_completed': row.isCompleted,
    'load_value': row.loadValue,
    'load_unit': row.loadUnit,
    'load_entered': row.loadEntered,
    'reps_value': row.repsValue,
    'reps_unit': row.repsUnit,
    'reps_entered': row.repsEntered,
    'duration_value': row.durationValue,
    'duration_unit': row.durationUnit,
    'duration_entered': row.durationEntered,
    'distance_value': row.distanceValue,
    'distance_unit': row.distanceUnit,
    'distance_entered': row.distanceEntered,
    'comment': row.comment,
    'side': row.side,
    'rpe': row.rpe,
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _loggedSetActivityImageFromSyncImage(
  Map<String, Object?> image,
) {
  final performedAt = _activityNullableDateTime(image, 'performed_at');
  return <String, Object?>{
    'id': _activityRequiredString(image, 'id'),
    'workout_id': _activityRequiredString(image, 'workout_id'),
    'exercise_id': _activityRequiredString(image, 'exercise_id'),
    'position': _activityRequiredInt(image, 'position'),
    'planned_rest_after': _activityNullableInt(image, 'planned_rest_after'),
    'performed_at': performedAt == null ? null : _iso(performedAt),
    'is_completed': _activityBoolWithDefault(image, 'is_completed', false),
    'load_value': _activityNullableDouble(image, 'load_value'),
    'load_unit': _activityNullableString(image, 'load_unit'),
    'load_entered': _activityNullableString(image, 'load_entered'),
    'reps_value': _activityNullableDouble(image, 'reps_value'),
    'reps_unit': _activityNullableString(image, 'reps_unit'),
    'reps_entered': _activityNullableString(image, 'reps_entered'),
    'duration_value': _activityNullableDouble(image, 'duration_value'),
    'duration_unit': _activityNullableString(image, 'duration_unit'),
    'duration_entered': _activityNullableString(image, 'duration_entered'),
    'distance_value': _activityNullableDouble(image, 'distance_value'),
    'distance_unit': _activityNullableString(image, 'distance_unit'),
    'distance_entered': _activityNullableString(image, 'distance_entered'),
    'comment': _activityNullableString(image, 'comment'),
    'side': _activityNullableString(image, 'side'),
    'rpe': _activityNullableDouble(image, 'rpe'),
    'updated_at': _iso(_activityRequiredDateTime(image, 'updated_at')),
    'deleted_at': _activityNullableDateTime(image, 'deleted_at') == null
        ? null
        : _iso(_activityNullableDateTime(image, 'deleted_at')!),
  };
}

Map<String, Object?> _restTimerImage(RestTimerRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'source_set_id': row.sourceSetId,
    'started_at': _iso(row.startedAt),
    'deadline_at': _iso(row.deadlineAt),
    'duration_seconds': row.durationSeconds,
    'alert_volume': row.alertVolume,
    'status': row.status,
    'alert_fired_at': row.alertFiredAt == null ? null : _iso(row.alertFiredAt!),
    'prepare_alert_fired_at':
        row.prepareAlertFiredAt == null ? null : _iso(row.prepareAlertFiredAt!),
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _intervalTimerImage(IntervalTimerRow row) {
  return <String, Object?>{
    'id': row.id,
    'workout_id': row.workoutId,
    'started_at': _iso(row.startedAt),
    'phase_started_at': _iso(row.phaseStartedAt),
    'deadline_at': _iso(row.deadlineAt),
    'current_step_index': row.currentStepIndex,
    'completed_set_count': row.completedSetCount,
    'alert_volume': row.alertVolume,
    'phase': row.phase,
    'status': row.status,
    'prepare_alert_fired_at':
        row.prepareAlertFiredAt == null ? null : _iso(row.prepareAlertFiredAt!),
    'updated_at': _iso(row.updatedAt),
    'deleted_at': row.deletedAt == null ? null : _iso(row.deletedAt!),
  };
}

Map<String, Object?> _inverseImageForUndo(
  ActivityLogEntry entry,
  DateTime timestamp,
) {
  final source = entry.beforeImage ?? entry.afterImage;
  if (source == null) {
    throw StateError('Activity entry has no invertible image: ${entry.id}.');
  }

  final target = Map<String, Object?>.from(source);
  target['updated_at'] = _iso(timestamp);
  if (entry.beforeImage == null) {
    target['deleted_at'] = _iso(timestamp);
  }
  return target;
}

bool _stringMapEquals(Map<String, String> left, Map<String, String> right) {
  if (left.length != right.length) {
    return false;
  }
  for (final key in left.keys) {
    if (right[key] != left[key]) {
      return false;
    }
  }
  return true;
}

bool _activityImagesEqual(
  Map<String, Object?> left,
  Map<String, Object?> right,
) {
  if (left.length != right.length) {
    return false;
  }
  for (final key in left.keys) {
    if (!right.containsKey(key) ||
        !_activityImageValuesEqual(left[key], right[key])) {
      return false;
    }
  }
  return true;
}

const _templateLinkWorkoutSnapshotFields = <String>{
  'workout_started_at',
  'workout_timezone',
  'workout_local_date',
  'workout_ended_at',
  'workout_comment',
  'workout_updated_at',
  'workout_deleted_at',
  'workout_exercises',
  'workout_exercise_groups',
  'workout_exercise_group_members',
};

/// Image keys an entity gained after its first release, each with the value
/// a row written before then means. An Activity Log entry from an older app
/// has no such key, and undo must still find its image current, so undo
/// compares images with these defaults filled in. The device decode leaves the
/// column alone for a missing key, and the server's
/// `SYNC_CARRY_FORWARD_PAYLOAD_KEYS` carries the stored value forward.
///
/// A Compound's `is_favorite` is also absent from every Agent Compound write
/// (the Agent API has no favourite field). The server carries a stored value
/// forward, but an Agent-created Compound has none, and the device decode
/// reads the missing key as false, so false is its default here.
///
/// A Meal's `timezone_offset_minutes` and `time_precision` arrived with schema
/// 65 (docs/designs/meal-logging.md §10). A Meal written before then has a
/// null offset and `instant` precision, so an image without the keys means
/// exactly those values.
///
/// A Compound's `purpose_ids` arrived with schema 66
/// (docs/designs/compound-purposes.md, D2), and its column default is `[]`.
///
/// A Metric's `lab_test_key` arrived with schema 68
/// (docs/designs/lab-results.md, Storage). Every Metric written before then
/// is a custom or body Metric, so an image without the key means null.
const _activityLaterAddedKeyDefaults = <String, Map<String, Object?>>{
  AppDatabase.metricsTable: <String, Object?>{'lab_test_key': null},
  AppDatabase.focusesTable: <String, Object?>{'color_hex': null},
  AppDatabase.compoundsTable: <String, Object?>{
    'is_favorite': false,
    'purpose_ids': '[]',
  },
  AppDatabase.mealsTable: <String, Object?>{
    'timezone_offset_minutes': null,
    'time_precision': 'instant',
  },
};

bool _activityImagesEqualForEntity(
  String entityTable,
  Map<String, Object?> left,
  Map<String, Object?> right,
) {
  final laterAddedDefaults = _activityLaterAddedKeyDefaults[entityTable];
  if (laterAddedDefaults != null) {
    left = <String, Object?>{...laterAddedDefaults, ...left};
    right = <String, Object?>{...laterAddedDefaults, ...right};
  }
  if (entityTable == AppDatabase.userProfileSectionsTable) {
    return _activityImagesEqual(
      _userProfileSectionImageNormalized(left),
      _userProfileSectionImageNormalized(right),
    );
  }
  if (entityTable == AppDatabase.protocolTargetOutcomesTable) {
    return _activityImagesEqual(
      _protocolTargetOutcomeImageNormalized(left),
      _protocolTargetOutcomeImageNormalized(right),
    );
  }
  final strengthKey = switch (entityTable) {
    AppDatabase.compoundsTable => 'strength',
    AppDatabase.dosesTable => 'compound_strength',
    _ => null,
  };
  if (strengthKey != null) {
    return _activityImagesEqual(
      _compoundStrengthImageNormalized(left, strengthKey),
      _compoundStrengthImageNormalized(right, strengthKey),
    );
  }
  if (entityTable != AppDatabase.templateLinksTable) {
    return _activityImagesEqual(left, right);
  }

  final normalizedLeft = Map<String, Object?>.from(left)
    ..removeWhere(
      (key, _) => _templateLinkWorkoutSnapshotFields.contains(key),
    );
  final normalizedRight = Map<String, Object?>.from(right)
    ..removeWhere(
      (key, _) => _templateLinkWorkoutSnapshotFields.contains(key),
    );
  return _activityImagesEqual(normalizedLeft, normalizedRight);
}

/// Compares by value at any depth, because a User Profile image nests its
/// `values`. A JSON number has one type, so `66` and `66.0` are equal: the server
/// returns the first for what the device stored as the second.
bool _activityImageValuesEqual(Object? left, Object? right) {
  if (left is num && right is num) {
    return left.toDouble() == right.toDouble();
  }
  if (left is Map && right is Map) {
    return left.length == right.length &&
        left.keys.every(
          (key) =>
              right.containsKey(key) &&
              _activityImageValuesEqual(left[key], right[key]),
        );
  }
  if (left is List && right is List) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index += 1) {
      if (!_activityImageValuesEqual(left[index], right[index])) {
        return false;
      }
    }
    return true;
  }
  return left == right;
}

ExerciseCategoriesCompanion _exerciseCategoryCompanionFromImage(
  Map<String, Object?> image,
) {
  return ExerciseCategoriesCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    sortOrder: Value<int>(_activityRequiredInt(image, 'sort_order')),
    colorHex: Value<String>(_activityRequiredString(image, 'color_hex')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ExercisesCompanion _exerciseCompanionFromImage(Map<String, Object?> image) {
  return ExercisesCompanion(
    libraryOrigin:
        Value<String>(_activityRequiredString(image, 'library_origin')),
    name: Value<String>(_activityRequiredString(image, 'name')),
    dimensionIds:
        Value<String>(_activityRequiredString(image, 'dimension_ids')),
    defaultLoadUnit: Value<String>(
      _activityRequiredString(image, 'default_load_unit'),
    ),
    loadMode: Value<String>(_activityRequiredString(image, 'load_mode')),
    recordProfile:
        Value<String>(_activityRequiredString(image, 'record_profile')),
    isFavorite: Value<bool>(_activityRequiredBool(image, 'is_favorite')),
    isUnilateral: Value<bool>(_activityRequiredBool(image, 'is_unilateral')),
    usesRpe: Value<bool>(_activityRequiredBool(image, 'uses_rpe')),
    categoryId: Value<String?>(_activityNullableString(image, 'category_id')),
    equipmentIds: Value<String>(
      _activityNullableString(image, 'equipment_ids') ?? '[]',
    ),
    focusIds: _imageFocusIds(image),
    notes: Value<String?>(_activityNullableString(image, 'notes')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ExerciseCategoriesCompanion _exerciseCategorySyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _exerciseCategoryCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

ExercisesCompanion _exerciseSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _exerciseCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

WorkoutSessionsCompanion _workoutSessionCompanionFromImage(
  Map<String, Object?> image,
) {
  return WorkoutSessionsCompanion(
    startedAt: Value<DateTime>(_activityRequiredDateTime(image, 'started_at')),
    timezone: Value<String>(_activityRequiredString(image, 'timezone')),
    localDate: Value<String>(_activityRequiredString(image, 'local_date')),
    endedAt: Value<DateTime?>(_activityNullableDateTime(image, 'ended_at')),
    comment: Value<String?>(_activityNullableString(image, 'comment')),
    focusId: _imageStringIfPresent(image, 'focus_id'),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MealsCompanion _mealCompanionFromImage(Map<String, Object?> image) {
  final startedAt = _activityRequiredDateTime(image, 'started_at');
  // Images from before schema 65 (an older device's push, an older undo) have
  // neither key: an absent key leaves the column as stored on update and
  // falls to the column default on insert (docs/designs/meal-logging.md §10).
  final timezoneOffsetMinutes = _imageIntIfPresent(
    image,
    'timezone_offset_minutes',
  );
  return MealsCompanion(
    mealType: Value<String>(_activityRequiredString(image, 'meal_type')),
    startedAt: Value<DateTime>(startedAt),
    timezone: Value<String>(_activityRequiredString(image, 'timezone')),
    localDate: Value<String>(
      _mealImageLocalDate(
        image,
        startedAt: startedAt,
        timezoneOffsetMinutes:
            timezoneOffsetMinutes.present ? timezoneOffsetMinutes.value : null,
      ),
    ),
    timezoneOffsetMinutes: timezoneOffsetMinutes,
    timePrecision: _imageNonNullStringIfPresent(image, 'time_precision'),
    endedAt: Value<DateTime?>(_activityNullableDateTime(image, 'ended_at')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// A Meal image's `local_date`, or, when it is missing or not a valid
/// `YYYY-MM-DD` date, the date re-derived from `started_at` and the image's
/// offset (the device zone for null) by `localDateAtOffset`, so a bad server
/// row no longer crashes pull (docs/designs/meal-logging.md §10).
String _mealImageLocalDate(
  Map<String, Object?> image, {
  required DateTime startedAt,
  required int? timezoneOffsetMinutes,
}) {
  final stored = image['local_date'];
  if (stored is String) {
    try {
      return NutritionDayDate.parse(stored).storageValue;
    } on FormatException {
      // Fall through to the derived date.
    }
  }
  return _nutritionDayDateAtOffset(startedAt, timezoneOffsetMinutes)
      .storageValue;
}

MealsCompanion _mealSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _mealCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

MealTypesCompanion _mealTypeCompanionFromImage(Map<String, Object?> image) {
  return MealTypesCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    sortOrder: Value<int>(_activityRequiredInt(image, 'sort_order')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MealTypesCompanion _mealTypeSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _mealTypeCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

NutritionGoalsCompanion _nutritionGoalCompanionFromImage(
  Map<String, Object?> image,
) {
  return NutritionGoalsCompanion(
    nutrientId: Value<String>(_activityRequiredString(image, 'nutrient_id')),
    targetValue: Value<double>(_activityRequiredDouble(image, 'target_value')),
    targetEntered: Value<String>(
      _activityRequiredString(image, 'target_entered'),
    ),
    unit: Value<String>(_activityRequiredString(image, 'unit')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

NutritionGoalsCompanion _nutritionGoalSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _nutritionGoalCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

FoodsCompanion _foodCompanionFromImage(Map<String, Object?> image) {
  return FoodsCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    foodSource: Value<String>(_activityRequiredString(image, 'food_source')),
    nutrientValuesJson: Value<String>(
      _activityRequiredString(image, 'nutrient_values_json'),
    ),
    isLiquid: Value<bool>(_activityRequiredBool(image, 'is_liquid')),
    servingLabel: Value<String?>(
      _activityNullableString(image, 'serving_label'),
    ),
    servingSize: Value<double?>(
      _activityNullableDouble(image, 'serving_size'),
    ),
    packageSize: Value<double?>(
      _activityNullableDouble(image, 'package_size'),
    ),
    recipeIngredientsJson: Value<String?>(
      _activityNullableString(image, 'recipe_ingredients_json'),
    ),
    recipeServingCount: Value<double?>(
      _activityNullableDouble(image, 'recipe_serving_count'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

FoodsCompanion _foodSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _foodCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

FoodEntriesCompanion _foodEntryCompanionFromImage(
  Map<String, Object?> image,
) {
  return FoodEntriesCompanion(
    mealId: Value<String>(_activityRequiredString(image, 'meal_id')),
    entryKind: Value<String>(_activityRequiredString(image, 'entry_kind')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    name: Value<String>(_activityRequiredString(image, 'name')),
    nutrientValuesJson: Value<String>(
      _activityRequiredString(image, 'nutrient_values_json'),
    ),
    foodId: Value<String?>(_activityNullableString(image, 'food_id')),
    portionJson: Value<String?>(_activityNullableString(image, 'portion_json')),
    foodSource: Value<String?>(_activityNullableString(image, 'food_source')),
    isLiquid: Value<bool?>(_activityNullableBool(image, 'is_liquid')),
    servingLabel: Value<String?>(
      _activityNullableString(image, 'serving_label'),
    ),
    servingSize: Value<double?>(
      _activityNullableDouble(image, 'serving_size'),
    ),
    packageSize: Value<double?>(
      _activityNullableDouble(image, 'package_size'),
    ),
    importSource: Value<String?>(
      _activityNullableString(image, 'import_source'),
    ),
    importExternalId: Value<String?>(
      _activityNullableString(image, 'import_external_id'),
    ),
    importProvider: Value<String?>(
      _activityNullableString(image, 'import_provider'),
    ),
    reviewFlagsJson: Value<String?>(
      _activityNullableString(image, 'review_flags_json'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

FoodEntriesCompanion _foodEntrySyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _foodEntryCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

CompoundsCompanion _compoundCompanionFromImage(Map<String, Object?> image) {
  return CompoundsCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    defaultUnit: Value<String>(_activityRequiredString(image, 'default_unit')),
    defaultRoute: Value<String>(
      _activityRequiredString(image, 'default_route'),
    ),
    strength: Value<String?>(_compoundStrengthImageField(image, 'strength')),
    // Nullable-with-default: older Activity Log images predating carry
    // no `is_favorite` key, and replaying/undoing them must not throw.
    isFavorite:
        Value<bool>(_activityNullableBool(image, 'is_favorite') ?? false),
    // An image from before schema 66, or a push that omits the key, leaves the
    // stored list alone, so an older device or an Agent edit can't erase tags.
    purposeIds: _imageNonNullStringIfPresent(image, 'purpose_ids'),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// A strength image field (a Compound's `strength`, a Dose's
/// `compound_strength`) as the column stores it: the canonical label, such as
/// `5 mg/capsule`, which [CompoundStrength.parse] reads.
///
/// The Agent write once stored `{value, massUnit, perUnit}` with registry unit
/// names instead, and an Agent undo on the server can restore such a payload,
/// so that object is read as the label it stands for. An object the label
/// can't hold (a unit outside the registry, an amount that isn't positive)
/// throws a [FormatException], which a sync pull quarantines instead of
/// failing the whole page.
String? _compoundStrengthImageField(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is! Map) {
    return _activityNullableString(image, key);
  }
  final amount = value['value'];
  final massUnit = value['massUnit'];
  final perUnit = value['perUnit'];
  if (amount is! num || massUnit is! String || perUnit is! String) {
    throw FormatException(
      'Strength image field $key must be a label or a value with two units.',
      value,
    );
  }
  try {
    return CompoundStrength(
      amount: amount.toDouble(),
      amountEntered: _compoundStrengthAmountText(amount),
      massUnit: doseUnitFromName(massUnit),
      perUnit: doseUnitFromName(perUnit),
    ).storageValue;
  } on ArgumentError catch (error) {
    throw FormatException(error.message.toString(), value);
  }
}

/// [amount] as the server writes it into a label (JavaScript's `String`), so
/// an integral double reads `5`, not `5.0`.
String _compoundStrengthAmountText(num amount) {
  if (amount is double &&
      amount.isFinite &&
      amount == amount.truncateToDouble() &&
      amount.abs() < 1e15) {
    return amount.toInt().toString();
  }
  return amount.toString();
}

/// [image] with an Agent-written strength object read as the label the
/// decoder stores, so undo compares it with the row the decoder wrote. An
/// object the decoder can't read is left as it is.
Map<String, Object?> _compoundStrengthImageNormalized(
  Map<String, Object?> image,
  String key,
) {
  if (image[key] is! Map) {
    return image;
  }
  try {
    return <String, Object?>{
      ...image,
      key: _compoundStrengthImageField(image, key),
    };
  } on FormatException {
    return image;
  }
}

DosesCompanion _doseCompanionFromImage(Map<String, Object?> image) {
  return DosesCompanion(
    compoundId: Value<String?>(_activityNullableString(image, 'compound_id')),
    compoundName:
        Value<String>(_activityRequiredString(image, 'compound_name')),
    compoundStrength: Value<String?>(
      _compoundStrengthImageField(image, 'compound_strength'),
    ),
    amountValue: Value<double>(_activityRequiredDouble(image, 'amount_value')),
    amountEntered: Value<String>(
      _activityRequiredString(image, 'amount_entered'),
    ),
    unit: Value<String>(_activityRequiredString(image, 'unit')),
    route: Value<String>(_activityRequiredString(image, 'route')),
    tookAt: Value<DateTime>(_activityRequiredDateTime(image, 'took_at')),
    timezone: Value<String>(_activityRequiredString(image, 'timezone')),
    localDate: Value<String>(_activityRequiredString(image, 'local_date')),
    // Nullable-with-default: a Dose logged before the offset was recorded,
    // and every image of one, carries no `timezone_offset_minutes` key. It
    // applies with a null offset; it is never treated as malformed.
    timezoneOffsetMinutes: Value<int?>(
      _activityNullableInt(image, 'timezone_offset_minutes'),
    ),
    provenance: Value<String>(_activityRequiredString(image, 'provenance')),
    // Nullable-with-default: Activity Log images predating carry no
    // `protocol_id`/`protocol_name` keys, and replaying/undoing them must not
    // throw — they simply replay as an untagged ad-hoc Dose.
    protocolId: Value<String?>(_activityNullableString(image, 'protocol_id')),
    protocolName:
        Value<String?>(_activityNullableString(image, 'protocol_name')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ProtocolSkipsCompanion _protocolSkipCompanionFromImage(
  Map<String, Object?> image,
) {
  return ProtocolSkipsCompanion(
    protocolId: Value<String>(_activityRequiredString(image, 'protocol_id')),
    compoundId: Value<String>(_activityRequiredString(image, 'compound_id')),
    localDate: Value<String>(_activityRequiredString(image, 'local_date')),
    plannedLocalTime:
        Value<String?>(_activityNullableString(image, 'planned_local_time')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// A `protocols` image in the plan shape. An image without
/// `start_local_date` or `reminders_enabled` (every image written before
/// the plan shape, which carried `start_date` instead), or with a bound or
/// Period its codec rejects, is malformed: it throws a [FormatException],
/// which a sync pull quarantines rather than applies.
ProtocolsCompanion _protocolCompanionFromImage(Map<String, Object?> image) {
  final period = _planImageJsonColumn(image, 'period');
  if (period != null) {
    ProtocolPeriod.fromJson(_planImageJson(period, 'period'));
  }
  final remindersEnabled = image['reminders_enabled'];
  if (remindersEnabled is! bool) {
    throw const FormatException(
      'Protocol image field reminders_enabled must be a boolean.',
    );
  }
  return ProtocolsCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    startLocalDate: Value<String>(
      _planImageLocalDate(image, 'start_local_date'),
    ),
    endLocalDate: Value<String?>(
      _planImageNullableLocalDate(image, 'end_local_date'),
    ),
    period: Value<String?>(period),
    remindersEnabled: Value<bool>(remindersEnabled),
    archivedOn: Value<String?>(
      _planImageNullableLocalDate(image, 'archived_on'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ProtocolCompoundsCompanion _protocolCompoundCompanionFromImage(
  Map<String, Object?> image,
) {
  return ProtocolCompoundsCompanion(
    protocolId: Value<String>(_activityRequiredString(image, 'protocol_id')),
    compoundId: Value<String>(_activityRequiredString(image, 'compound_id')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    archivedOn: Value<String?>(
      _planImageNullableLocalDate(image, 'archived_on'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// One Schedule Version's image in the plan shape. An image without
/// `effective_from` or `rule` (every image written before the plan shape,
/// which carried `frequency` instead), or with a value its codec rejects,
/// is malformed: it throws a [FormatException], which a sync pull
/// quarantines rather than applies.
SchedulesCompanion _scheduleCompanionFromImage(Map<String, Object?> image) {
  final rule = _planImageJsonColumn(image, 'rule');
  if (rule == null) {
    throw const FormatException('Schedule image field rule is missing.');
  }
  ScheduleRule.fromJson(_planImageJson(rule, 'rule'));
  return SchedulesCompanion(
    protocolCompoundId:
        Value<String>(_activityRequiredString(image, 'protocol_compound_id')),
    effectiveFrom: Value<String>(
      _planImageLocalDate(image, 'effective_from'),
    ),
    rule: Value<String>(rule),
    doseAmountValue:
        Value<double?>(_activityNullableDouble(image, 'dose_amount_value')),
    doseAmountEntered:
        Value<String?>(_activityNullableString(image, 'dose_amount_entered')),
    doseUnit: Value<String?>(_activityNullableString(image, 'dose_unit')),
    route: Value<String?>(_activityNullableString(image, 'route')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

String? _planImageNullableString(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null || value is String) {
    return value as String?;
  }
  throw FormatException('Plan image field $key must be a string.', value);
}

/// A JSON column's image value (`rule`, `period`) as the column stores it:
/// JSON text. The app writes JSON text, as it does for every JSON column;
/// a writer that sent the decoded JSON object instead is read the same way.
String? _planImageJsonColumn(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is Map<String, Object?>) {
    return jsonEncode(value);
  }
  return _planImageNullableString(image, key);
}

/// A required `YYYY-MM-DD` plan image field, as stored.
String _planImageLocalDate(Map<String, Object?> image, String key) {
  final value = _planImageNullableString(image, key);
  if (value == null) {
    throw FormatException('Plan image field $key is missing.');
  }
  return ProtocolDayDate.parse(value).storageValue;
}

String? _planImageNullableLocalDate(Map<String, Object?> image, String key) {
  final value = _planImageNullableString(image, key);
  return value == null ? null : ProtocolDayDate.parse(value).storageValue;
}

Object? _planImageJson(String encoded, String key) {
  try {
    return jsonDecode(encoded);
  } on FormatException catch (error) {
    throw FormatException(
      'Plan image field $key is not JSON: ${error.message}',
    );
  }
}

/// One target outcome's image, as the app writes it or as an Agent stored it.
/// Before docs/designs/protocol-target-outcome-sync-shape.md an Agent write
/// stored the kind as `outcome_kind` and no `position`, and an Agent undo on
/// the server can restore such a payload, so the kind and position are read
/// through [_protocolTargetOutcomeImageKind] and
/// [_protocolTargetOutcomeImagePosition]. A kind outside the registry throws
/// an [ArgumentError] and a missing one a [FormatException], so a sync pull
/// quarantines that one change instead of storing a row no Protocol read can
/// resolve, or failing the whole page.
ProtocolTargetOutcomesCompanion _protocolTargetOutcomeCompanionFromImage(
  Map<String, Object?> image,
) {
  final kindName = _protocolTargetOutcomeImageKind(image);
  if (kindName == null) {
    throw const FormatException(
      'Protocol target outcome image field kind is missing.',
    );
  }
  return ProtocolTargetOutcomesCompanion(
    protocolId: Value<String>(_activityRequiredString(image, 'protocol_id')),
    kind: Value<String>(protocolOutcomeKindFromName(kindName).name),
    metricId: Value<String?>(_activityNullableString(image, 'metric_id')),
    position: Value<int>(_protocolTargetOutcomeImagePosition(image)),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// The image's `kind` when it is a string, else the `outcome_kind` an Agent
/// write stored before the app's shape was used, else null.
String? _protocolTargetOutcomeImageKind(Map<String, Object?> image) {
  final kind = image['kind'];
  if (kind is String) {
    return kind;
  }
  final legacyKind = image['outcome_kind'];
  return legacyKind is String ? legacyKind : null;
}

/// The image's `position`, or 0 when it has none (an Agent write stored none
/// before the app's shape was used). Any other non-integer throws a
/// [FormatException], which a sync pull quarantines.
int _protocolTargetOutcomeImagePosition(Map<String, Object?> image) {
  final position = image['position'];
  if (position == null) {
    return 0;
  }
  if (position is int) {
    return position;
  }
  if (position is num && position.toInt() == position) {
    return position.toInt();
  }
  throw FormatException(
    'Protocol target outcome image field position must be an integer.',
    position,
  );
}

/// [image] with an old Agent-written kind and position read as the decoder
/// reads them, so undo compares it with the row the decoder stored.
Map<String, Object?> _protocolTargetOutcomeImageNormalized(
  Map<String, Object?> image,
) {
  final normalized = Map<String, Object?>.from(image)..remove('outcome_kind');
  final kind = _protocolTargetOutcomeImageKind(image);
  if (kind != null) {
    normalized['kind'] = kind;
  }
  if (image['position'] == null) {
    normalized['position'] = 0;
  }
  return normalized;
}

CompoundsCompanion _compoundSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _compoundCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

DosesCompanion _doseSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _doseCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

ProtocolSkipsCompanion _protocolSkipSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _protocolSkipCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

ProtocolsCompanion _protocolSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _protocolCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

ProtocolCompoundsCompanion _protocolCompoundSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _protocolCompoundCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

SchedulesCompanion _scheduleSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _scheduleCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

ProtocolTargetOutcomesCompanion _protocolTargetOutcomeSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _protocolTargetOutcomeCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

WorkoutExercisesCompanion _workoutExerciseCompanionFromImage(
  Map<String, Object?> image,
) {
  return WorkoutExercisesCompanion(
    workoutId: Value<String>(_activityRequiredString(image, 'workout_id')),
    exerciseId: Value<String>(_activityRequiredString(image, 'exercise_id')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ExerciseGroupsCompanion _exerciseGroupCompanionFromImage(
  Map<String, Object?> image,
) {
  return ExerciseGroupsCompanion(
    workoutId: Value<String>(_activityRequiredString(image, 'workout_id')),
    name: Value<String>(_activityRequiredString(image, 'name')),
    colorHex: Value<String>(_activityRequiredString(image, 'color_hex')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

ExerciseGroupMembersCompanion _exerciseGroupMemberCompanionFromImage(
  Map<String, Object?> image,
) {
  return ExerciseGroupMembersCompanion(
    groupId: Value<String>(_activityRequiredString(image, 'group_id')),
    workoutExerciseId: Value<String>(
      _activityRequiredString(image, 'workout_exercise_id'),
    ),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

WorkoutTemplatesCompanion _workoutTemplateCompanionFromImage(
  Map<String, Object?> image,
) {
  return WorkoutTemplatesCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    notes: Value<String?>(_activityNullableString(image, 'notes')),
    focusId: _imageStringIfPresent(image, 'focus_id'),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

TemplateExercisesCompanion _templateExerciseCompanionFromImage(
  Map<String, Object?> image,
) {
  return TemplateExercisesCompanion(
    workoutTemplateId: Value<String>(
      _activityRequiredString(image, 'workout_template_id'),
    ),
    exerciseId: Value<String>(_activityRequiredString(image, 'exercise_id')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    note: Value<String?>(_activityNullableString(image, 'note')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

TemplateGroupsCompanion _templateGroupCompanionFromImage(
  Map<String, Object?> image,
) {
  return TemplateGroupsCompanion(
    workoutTemplateId: Value<String>(
      _activityRequiredString(image, 'workout_template_id'),
    ),
    name: Value<String>(_activityRequiredString(image, 'name')),
    colorHex: Value<String>(_activityRequiredString(image, 'color_hex')),
    rounds: Value<int>(_activityRequiredInt(image, 'rounds')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

TemplateGroupMembersCompanion _templateGroupMemberCompanionFromImage(
  Map<String, Object?> image,
) {
  return TemplateGroupMembersCompanion(
    groupId: Value<String>(_activityRequiredString(image, 'group_id')),
    templateExerciseId: Value<String>(
      _activityRequiredString(image, 'template_exercise_id'),
    ),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

PrescriptionsCompanion _prescriptionCompanionFromImage(
  Map<String, Object?> image,
) {
  return PrescriptionsCompanion(
    templateExerciseId: Value<String>(
      _activityRequiredString(image, 'template_exercise_id'),
    ),
    mode: Value<String>(_activityRequiredString(image, 'mode')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    repeat: Value<int>(_activityRequiredInt(image, 'repeat')),
    restAfter: Value<int?>(_activityNullableInt(image, 'rest_after')),
    loadValue: Value<double?>(_activityNullableDouble(image, 'load_value')),
    loadUnit: Value<String?>(_activityNullableString(image, 'load_unit')),
    loadEntered: Value<String?>(_activityNullableString(image, 'load_entered')),
    repsValue: Value<double?>(_activityNullableDouble(image, 'reps_value')),
    repsUnit: Value<String?>(_activityNullableString(image, 'reps_unit')),
    repsEntered: Value<String?>(_activityNullableString(image, 'reps_entered')),
    durationValue:
        Value<double?>(_activityNullableDouble(image, 'duration_value')),
    durationUnit:
        Value<String?>(_activityNullableString(image, 'duration_unit')),
    durationEntered: Value<String?>(
      _activityNullableString(image, 'duration_entered'),
    ),
    distanceValue:
        Value<double?>(_activityNullableDouble(image, 'distance_value')),
    distanceUnit:
        Value<String?>(_activityNullableString(image, 'distance_unit')),
    distanceEntered: Value<String?>(
      _activityNullableString(image, 'distance_entered'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

TemplateLinksCompanion _templateLinkCompanionFromImage(
  Map<String, Object?> image,
) {
  return TemplateLinksCompanion(
    workoutId: Value<String>(_activityRequiredString(image, 'workout_id')),
    workoutTemplateId: Value<String>(
      _activityRequiredString(image, 'workout_template_id'),
    ),
    routineId: Value<String?>(_activityNullableString(image, 'routine_id')),
    slot: Value<int?>(_activityNullableInt(image, 'slot')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

PlanRoutinesCompanion _planRoutineCompanionFromImage(
  Map<String, Object?> image,
) {
  return PlanRoutinesCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    notes: Value<String?>(_activityNullableString(image, 'notes')),
    cadenceKind: Value<String?>(_activityNullableString(image, 'cadence_kind')),
    cadenceWindow: Value<int?>(_activityNullableInt(image, 'cadence_window')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

RoutineEntriesCompanion _routineEntryCompanionFromImage(
  Map<String, Object?> image,
) {
  return RoutineEntriesCompanion(
    routineId: Value<String>(_activityRequiredString(image, 'routine_id')),
    workoutTemplateId: Value<String>(
      _activityRequiredString(image, 'workout_template_id'),
    ),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    slot: Value<int?>(_activityNullableInt(image, 'slot')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

LoggedSetsCompanion _loggedSetCompanionFromImage(Map<String, Object?> image) {
  return LoggedSetsCompanion(
    workoutId: Value<String>(_activityRequiredString(image, 'workout_id')),
    exerciseId: Value<String>(_activityRequiredString(image, 'exercise_id')),
    position: Value<int>(_activityRequiredInt(image, 'position')),
    plannedRestAfter:
        Value<int?>(_activityNullableInt(image, 'planned_rest_after')),
    performedAt:
        Value<DateTime?>(_activityNullableDateTime(image, 'performed_at')),
    isCompleted: Value<bool>(
      _activityBoolWithDefault(image, 'is_completed', false),
    ),
    loadValue: Value<double?>(_activityNullableDouble(image, 'load_value')),
    loadUnit: Value<String?>(_activityNullableString(image, 'load_unit')),
    loadEntered: Value<String?>(_activityNullableString(image, 'load_entered')),
    repsValue: Value<double?>(_activityNullableDouble(image, 'reps_value')),
    repsUnit: Value<String?>(_activityNullableString(image, 'reps_unit')),
    repsEntered: Value<String?>(_activityNullableString(image, 'reps_entered')),
    durationValue:
        Value<double?>(_activityNullableDouble(image, 'duration_value')),
    durationUnit:
        Value<String?>(_activityNullableString(image, 'duration_unit')),
    durationEntered: Value<String?>(
      _activityNullableString(image, 'duration_entered'),
    ),
    distanceValue:
        Value<double?>(_activityNullableDouble(image, 'distance_value')),
    distanceUnit:
        Value<String?>(_activityNullableString(image, 'distance_unit')),
    distanceEntered: Value<String?>(
      _activityNullableString(image, 'distance_entered'),
    ),
    comment: Value<String?>(_activityNullableString(image, 'comment')),
    side: Value<String?>(_activityNullableString(image, 'side')),
    rpe: Value<double?>(_activityNullableDouble(image, 'rpe')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

LoggedSetsCompanion _loggedSetSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _loggedSetCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

RestTimersCompanion _restTimerCompanionFromImage(Map<String, Object?> image) {
  return RestTimersCompanion(
    workoutId: Value<String?>(_activityNullableString(image, 'workout_id')),
    sourceSetId:
        Value<String?>(_activityNullableString(image, 'source_set_id')),
    startedAt: Value<DateTime>(_activityRequiredDateTime(image, 'started_at')),
    deadlineAt:
        Value<DateTime>(_activityRequiredDateTime(image, 'deadline_at')),
    durationSeconds:
        Value<int>(_activityRequiredInt(image, 'duration_seconds')),
    alertVolume: Value<double>(_activityRequiredDouble(image, 'alert_volume')),
    status: Value<String>(_activityRequiredString(image, 'status')),
    alertFiredAt: Value<DateTime?>(
      _activityNullableDateTime(image, 'alert_fired_at'),
    ),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

IntervalTimersCompanion _intervalTimerCompanionFromImage(
  Map<String, Object?> image,
) {
  return IntervalTimersCompanion(
    workoutId: Value<String>(_activityRequiredString(image, 'workout_id')),
    startedAt: Value<DateTime>(_activityRequiredDateTime(image, 'started_at')),
    phaseStartedAt: Value<DateTime>(
      _activityRequiredDateTime(image, 'phase_started_at'),
    ),
    deadlineAt:
        Value<DateTime>(_activityRequiredDateTime(image, 'deadline_at')),
    currentStepIndex:
        Value<int>(_activityRequiredInt(image, 'current_step_index')),
    completedSetCount:
        Value<int>(_activityRequiredInt(image, 'completed_set_count')),
    alertVolume: Value<double>(_activityRequiredDouble(image, 'alert_volume')),
    phase: Value<String>(_activityRequiredString(image, 'phase')),
    status: Value<String>(_activityRequiredString(image, 'status')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MeasurementsCompanion _measurementCompanionFromImage(
  Map<String, Object?> image,
) {
  return MeasurementsCompanion(
    name: Value<String>(_activityRequiredString(image, 'name')),
    unit: Value<String>(_activityRequiredString(image, 'unit')),
    goalType: Value<String>(_activityRequiredString(image, 'goal_type')),
    targetValue: Value<double?>(_activityNullableDouble(image, 'target_value')),
    enabled: Value<bool>(_activityRequiredBool(image, 'enabled')),
    sortOrder: Value<int>(_activityRequiredInt(image, 'sort_order')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MeasurementEntriesCompanion _measurementEntryCompanionFromImage(
  Map<String, Object?> image,
) {
  return MeasurementEntriesCompanion(
    measurementId:
        Value<String>(_activityRequiredString(image, 'measurement_id')),
    value: Value<double>(_activityRequiredDouble(image, 'value')),
    valueEntered: Value<String>(
      _activityRequiredString(image, 'value_entered'),
    ),
    measuredAt:
        Value<DateTime>(_activityRequiredDateTime(image, 'measured_at')),
    comment: Value<String?>(_activityNullableString(image, 'comment')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

/// The stored Metric's `lab_test_key`, or null when it has none or there is
/// no row with [id].
Future<String?> _storedMetricLabTestKey(AppDatabase database, String id) async {
  final query = database.selectOnly(database.metrics)
    ..addColumns([database.metrics.labTestKey])
    ..where(database.metrics.id.equals(id));
  final row = await query.getSingleOrNull();
  return row?.read(database.metrics.labTestKey);
}

/// The Metric columns an image writes, for a pull and for an Activity Log
/// undo or redo.
///
/// `lab_test_key` is write-once (docs/designs/lab-results.md, Storage): the
/// column is written only when [storedLabTestKey] (the key the stored row
/// holds, null when there is no row) is null and the image carries a non-null
/// string key. An image that omits the key, sends null or sends another key
/// leaves the column absent, so a stray null never turns a Lab Metric back
/// into a custom Metric and a key never moves to another Lab Test.
MetricsCompanion _metricCompanionFromImage(
  Map<String, Object?> image, {
  String? storedLabTestKey,
}) {
  final imageLabTestKey = image['lab_test_key'];
  return MetricsCompanion(
    labTestKey: storedLabTestKey == null && imageLabTestKey is String
        ? Value<String?>(imageLabTestKey)
        : const Value<String?>.absent(),
    name: Value<String>(_activityRequiredString(image, 'name')),
    unit: Value<String>(_activityRequiredString(image, 'unit')),
    valueShape: Value<String>(_activityRequiredString(image, 'value_shape')),
    metricGroup: Value<String>(_activityRequiredString(image, 'metric_group')),
    goalType: Value<String?>(_activityNullableString(image, 'goal_type')),
    goalTargetValue:
        Value<double?>(_activityNullableDouble(image, 'goal_target_value')),
    enabled: Value<bool>(_activityRequiredBool(image, 'enabled')),
    pinned: Value<bool>(_activityRequiredBool(image, 'pinned')),
    sortOrder: Value<int>(_activityRequiredInt(image, 'sort_order')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MetricsCompanion _metricSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
  String? storedLabTestKey,
}) {
  return _metricCompanionFromImage(
    image,
    storedLabTestKey: storedLabTestKey,
  ).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

MetricReadingsCompanion _metricReadingCompanionFromImage(
  Map<String, Object?> image,
) {
  return MetricReadingsCompanion(
    metricId: Value<String>(_activityRequiredString(image, 'metric_id')),
    valueJson: Value<String>(_activityRequiredString(image, 'value_json')),
    scalarValue: Value<double?>(_activityNullableDouble(image, 'scalar_value')),
    scalarEntered:
        Value<String?>(_activityNullableString(image, 'scalar_entered')),
    atTime: Value<DateTime?>(_activityNullableDateTime(image, 'at_time')),
    windowStartedAt: Value<DateTime?>(
      _activityNullableDateTime(image, 'window_started_at'),
    ),
    windowEndedAt: Value<DateTime?>(
      _activityNullableDateTime(image, 'window_ended_at'),
    ),
    provenance: Value<String>(_activityRequiredString(image, 'provenance')),
    source: Value<String>(_activityRequiredString(image, 'source')),
    externalId: Value<String?>(_activityNullableString(image, 'external_id')),
    comment: Value<String?>(_activityNullableString(image, 'comment')),
    updatedAt: Value<DateTime>(_activityRequiredDateTime(image, 'updated_at')),
    deletedAt: Value<DateTime?>(_activityNullableDateTime(image, 'deleted_at')),
  );
}

MetricReadingsCompanion _metricReadingSyncCompanionFromImage(
  Map<String, Object?> image, {
  required String syncDeviceId,
}) {
  return _metricReadingCompanionFromImage(image).copyWith(
    id: Value<String>(_activityRequiredString(image, 'id')),
    syncDeviceId: Value<String?>(syncDeviceId),
    syncPreviouslySynced: const Value<bool>(true),
  );
}

String _activityRequiredString(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is String) {
    return value;
  }
  throw StateError('Activity image field $key must be a string.');
}

String? _activityNullableString(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null || value is String) {
    return value as String?;
  }
  throw StateError('Activity image field $key must be a string or null.');
}

int _activityRequiredInt(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is int) {
    return value;
  }
  if (value is num && value.toInt() == value) {
    return value.toInt();
  }
  throw StateError('Activity image field $key must be an integer.');
}

int? _activityNullableInt(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num && value.toInt() == value) {
    return value.toInt();
  }
  throw StateError('Activity image field $key must be an integer or null.');
}

double _activityRequiredDouble(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is num) {
    return value.toDouble();
  }
  throw StateError('Activity image field $key must be a number.');
}

double? _activityNullableDouble(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  throw StateError('Activity image field $key must be a number or null.');
}

bool _activityRequiredBool(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is bool) {
    return value;
  }
  throw StateError('Activity image field $key must be a boolean.');
}

bool _activityBoolWithDefault(
  Map<String, Object?> image,
  String key,
  bool defaultValue,
) {
  final value = image[key];
  if (value == null) {
    return defaultValue;
  }
  if (value is bool) {
    return value;
  }
  throw StateError('Activity image field $key must be a boolean or absent.');
}

bool? _activityNullableBool(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null || value is bool) {
    return value as bool?;
  }
  throw StateError('Activity image field $key must be a boolean or null.');
}

DateTime _activityRequiredDateTime(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value is DateTime) {
    return value.toUtc();
  }
  if (value is String) {
    return DateTime.parse(value).toUtc();
  }
  throw StateError('Activity image field $key must be a date-time string.');
}

DateTime? _activityNullableDateTime(Map<String, Object?> image, String key) {
  final value = image[key];
  if (value == null) {
    return null;
  }
  if (value is DateTime) {
    return value.toUtc();
  }
  if (value is String) {
    return DateTime.parse(value).toUtc();
  }
  throw StateError(
    'Activity image field $key must be a date-time string or null.',
  );
}

String _normalizeExerciseNameForStorage(String name) {
  return name.trim();
}

String _normalizeCategoryName(String name) {
  return name.trim().toLowerCase();
}

String _normalizeCategoryNameForStorage(String name) {
  return name.trim();
}

/// A reorder names each active row exactly once: no duplicates, no archived
/// or unknown ids, none left out.
void _requireEachActiveIdOnce(
  List<String> orderedIds,
  Iterable<String> activeIds, {
  required String name,
  required String noun,
}) {
  final active = activeIds.toSet();
  if (orderedIds.length != active.length ||
      orderedIds.toSet().length != orderedIds.length ||
      !orderedIds.every(active.contains)) {
    throw ArgumentError.value(
      orderedIds,
      name,
      'Ordering must include each active $noun exactly once.',
    );
  }
}

String _normalizeGroupNameForStorage(String name) {
  final normalized = name.trim();
  if (normalized.isEmpty) {
    throw ArgumentError.value(name, 'name', 'Exercise group name is required.');
  }
  return normalized;
}

String _normalizeMealTypeForStorage(String mealType) {
  final normalized = mealType.trim();
  if (normalized.isEmpty) {
    throw ArgumentError.value(
      mealType,
      'mealType',
      'Meal Type is required.',
    );
  }
  return normalized;
}

String _normalizeMealTypeName(String mealType) {
  return _normalizeMealTypeForStorage(mealType).toLowerCase();
}

String _normalizeFoodEntryNameForStorage(String name) {
  final normalized = name.trim();
  if (normalized.isEmpty) {
    throw ArgumentError.value(name, 'name', 'Food Entry name is required.');
  }
  return normalized;
}

String _normalizeFoodName(String name) {
  return name.trim().toLowerCase();
}

int _normalizeMealTypeSortOrder(int sortOrder) {
  if (sortOrder < 0) {
    throw ArgumentError.value(
      sortOrder,
      'sortOrder',
      'Meal Type display order must not be negative.',
    );
  }
  return sortOrder;
}

String _normalizeFoodNameForStorage(String name) {
  final normalized = name.trim();
  if (normalized.isEmpty) {
    throw ArgumentError.value(name, 'name', 'Food name is required.');
  }
  return normalized;
}

_NormalizedServing _normalizeServing({
  required String? label,
  required double? size,
}) {
  final normalizedLabel = _normalizeOptionalText(label);
  final normalizedSize = _normalizeOptionalPositive(size, 'servingSize');
  if ((normalizedLabel == null) != (normalizedSize == null)) {
    throw ArgumentError(
      'Serving label and serving size must be provided together.',
    );
  }
  return _NormalizedServing(normalizedLabel, normalizedSize);
}

double? _normalizeOptionalPositive(double? value, String name) {
  if (value == null) {
    return null;
  }
  if (!value.isFinite || value <= 0) {
    throw ArgumentError.value(value, name, '$name must be positive.');
  }
  return value;
}

String? _normalizeOptionalText(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

String _normalizeRequiredText(String value, String name) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    throw ArgumentError.value(value, name, '$name is required.');
  }
  return trimmed;
}

class _NormalizedServing {
  const _NormalizedServing(this.label, this.size);

  final String? label;
  final double? size;
}

class _NormalizedRecipeDraft {
  const _NormalizedRecipeDraft({
    required this.ingredients,
    required this.servingCount,
    required this.nutrition,
  });

  final List<RecipeIngredient> ingredients;
  final double servingCount;
  final RecipeNutrition nutrition;
}

int _nextPosition<T>(Iterable<T> rows, int Function(T row) positionOf) {
  var next = 0;
  for (final row in rows) {
    final position = positionOf(row);
    if (position >= next) {
      next = position + 1;
    }
  }
  return next;
}

String _nextCategoryColor(int index) {
  return _categoryColorPalette[index % _categoryColorPalette.length];
}

String _normalizeColorHex(String colorHex) {
  final trimmed = colorHex.trim();
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(trimmed)) {
    throw ArgumentError.value(
      colorHex,
      'colorHex',
      'Expected a #RRGGBB color.',
    );
  }
  return trimmed.toUpperCase();
}

const _categoryColorPalette = <String>[
  '#2F6FED',
  '#1F9D55',
  '#E11D48',
  '#7C3AED',
  '#EA580C',
  '#0891B2',
];

String _encodeDimensions(ExerciseType type) {
  return jsonEncode(
    type.dimensions.map((dimension) => dimension.name).toList(),
  );
}

ExerciseType _decodeDimensions(String encoded) {
  final dimensionNames = jsonDecode(encoded) as List<Object?>;
  return ExerciseType(
    dimensionNames.map((name) => DimensionId.values.byName(name! as String)),
  );
}

/// The `loadMode` a new Platform row gets.
const ExerciseLoadMode _insertedLoadMode = ExerciseLoadMode.added;

/// The stored JSON list in [encoded], or null if it is not one.
List<Object?>? _storedJsonList(String encoded) {
  try {
    final decoded = jsonDecode(encoded);
    return decoded is List ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// The Exercise Type in [encoded], or null where `_decodeDimensions` would
/// throw: anything but a JSON list of unique Dimension names.
ExerciseType? _storedExerciseType(String encoded) {
  final names = _storedJsonList(encoded);
  if (names == null) {
    return null;
  }
  final byName = DimensionId.values.asNameMap();
  final dimensions = <DimensionId>{};
  for (final name in names) {
    final dimension = byName[name];
    if (dimension == null || !dimensions.add(dimension)) {
      return null;
    }
  }
  return ExerciseType(dimensions);
}

ExerciseLoadMode? _storedLoadMode(ExerciseRow row) {
  return ExerciseLoadMode.values.asNameMap()[row.loadMode];
}

bool _isReadableLoadUnit(ExerciseRow row) {
  return TrainingUnit.values.asNameMap().containsKey(row.defaultLoadUnit);
}

bool _isReadableRecordProfile(ExerciseRow row) {
  return RecordProfile.values.asNameMap().containsKey(row.recordProfile);
}

String _encodeEquipment(List<ExerciseEquipment> equipment) {
  return jsonEncode(_normalizedEquipmentIds(equipment));
}

List<ExerciseEquipment> _decodeEquipment(String encoded) {
  final equipmentIds = jsonDecode(encoded) as List<Object?>;
  return equipmentIds
      .whereType<String>()
      .where((id) => id.trim().isNotEmpty)
      .map(ExerciseEquipment.fromId)
      .toList(growable: false);
}

List<String> _normalizedEquipmentIds(Iterable<ExerciseEquipment> equipment) {
  final ids = <String>[];
  final seen = <String>{};
  for (final item in equipment) {
    final id = item.id.trim();
    if (id.isEmpty || !seen.add(id)) {
      continue;
    }
    ids.add(id);
  }
  return ids;
}

LoggedSet _loggedSetValuesFromRow(LoggedSetRow row) {
  final values = <SetDimensionValue>[];
  _addSetValue(
    values,
    dimension: DimensionId.load,
    entered: row.loadEntered,
    unitName: row.loadUnit,
  );
  _addSetValue(
    values,
    dimension: DimensionId.reps,
    entered: row.repsEntered,
    unitName: row.repsUnit,
  );
  _addSetValue(
    values,
    dimension: DimensionId.duration,
    entered: row.durationEntered,
    unitName: row.durationUnit,
  );
  _addSetValue(
    values,
    dimension: DimensionId.distance,
    entered: row.distanceEntered,
    unitName: row.distanceUnit,
  );

  return values.isEmpty ? LoggedSet.completion() : LoggedSet.fromValues(values);
}

/// The fields of one memory Workouts row, U+001F between them.
abstract final class _MemoryWorkoutRow {
  static const exerciseId = 0;
  static const workoutId = 1;
  static const workoutStartedAt = 2;
  static const workoutDeleted = 3;
  static const linkId = 4;
  static const workoutTemplateId = 5;
}

/// The fields of one memory Sets row, U+001F between them.
abstract final class _MemorySetsRow {
  static const exerciseId = 0;
  static const workoutId = 1;

  /// The Workout's Sets of the exercise, U+001D between Sets. Each Set is
  /// its id, its position, then each dimension's entered text and unit in
  /// [DimensionId] order, U+001E between fields.
  static const sets = 2;
}

/// How many Workouts of each exercise the first memory read takes; each
/// later read takes twice as many. The Last Session is usually the latest
/// Workout, so the first read is usually the only one.
const _memoryFirstReadBatch = 4;

/// The most Workout ids one memory Sets query binds.
const _memoryWorkoutIdsPerQuery = 500;

/// The order [LoggedSetRepository.rememberSetsFor] reads [workouts]' Sets
/// in: when [current] has a Workout Template, the Workouts linked to it
/// first, then the rest; each group latest first
/// ([compareMemoryCandidateWorkoutsLatestFirst]).
List<String> _memoryReadOrder(
  MemoryWorkoutRef current,
  List<MemoryCandidateWorkout> workouts,
) {
  final templateId = current.workoutTemplateId;
  int group(MemoryCandidateWorkout workout) =>
      templateId != null && workout.workoutTemplateId == templateId ? 0 : 1;
  final ordered = [...workouts]..sort((a, b) {
      final byGroup = group(a).compareTo(group(b));
      return byGroup != 0
          ? byGroup
          : compareMemoryCandidateWorkoutsLatestFirst(a, b);
    });
  return [for (final workout in ordered) workout.id];
}

/// A memory candidate's values from their packed fields: each dimension's
/// entered text and unit in [DimensionId] order, U+001E between them. An
/// absent value is packed as an empty string (no stored entered text is ever
/// empty).
LoggedSet _memoryValuesFromPacked(String packed) {
  final fields = packed.split('\u001e');
  final values = <SetDimensionValue>[];
  for (final dimension in DimensionId.values) {
    final entered = fields[dimension.index * 2];
    final unitName = fields[dimension.index * 2 + 1];
    _addSetValue(
      values,
      dimension: dimension,
      entered: entered.isEmpty ? null : entered,
      unitName: unitName.isEmpty ? null : unitName,
    );
  }
  return values.isEmpty ? LoggedSet.completion() : LoggedSet.fromValues(values);
}

void _addSetValue(
  List<SetDimensionValue> values, {
  required DimensionId dimension,
  required String? entered,
  required String? unitName,
}) {
  if (entered == null || unitName == null) {
    return;
  }

  values.add(
    SetDimensionValue(
      dimension: dimension,
      entered: entered,
      unit: TrainingUnit.values.byName(unitName),
    ),
  );
}

_LoggedSetColumns _setColumns(LoggedSet set) {
  return _LoggedSetColumns(
    load: _dimensionColumns(set.valueFor(DimensionId.load)),
    reps: _dimensionColumns(set.valueFor(DimensionId.reps)),
    duration: _dimensionColumns(set.valueFor(DimensionId.duration)),
    distance: _dimensionColumns(set.valueFor(DimensionId.distance)),
  );
}

_LoggedSetColumns _loggedSetColumnsFromRow(LoggedSetRow row) {
  return _LoggedSetColumns(
    load: _DimensionColumns(
      value: row.loadValue,
      unit: row.loadUnit,
      entered: row.loadEntered,
    ),
    reps: _DimensionColumns(
      value: row.repsValue,
      unit: row.repsUnit,
      entered: row.repsEntered,
    ),
    duration: _DimensionColumns(
      value: row.durationValue,
      unit: row.durationUnit,
      entered: row.durationEntered,
    ),
    distance: _DimensionColumns(
      value: row.distanceValue,
      unit: row.distanceUnit,
      entered: row.distanceEntered,
    ),
  );
}

_DimensionColumns _dimensionColumns(SetDimensionValue? value) {
  return _DimensionColumns(
    value: value?.numericValue,
    unit: value?.unit.name,
    entered: value?.entered,
  );
}

double _normalizeAlertVolume(double volume) {
  if (volume.isNaN) {
    throw ArgumentError.value(
      volume,
      'volume',
      'Alert volume must be a number.',
    );
  }
  return volume.clamp(0, 1).toDouble();
}

LoggedSetsCompanion _loggedSetInsertCompanion({
  required String id,
  required String workoutId,
  required String exerciseId,
  required int position,
  required bool isCompleted,
  required _LoggedSetColumns columns,
  required Duration? plannedRestAfter,
  required DateTime? performedAt,
  required String? comment,
  required SetSide? side,
  required double? rpe,
  required DateTime updatedAt,
}) {
  return LoggedSetsCompanion.insert(
    id: id,
    workoutId: workoutId,
    exerciseId: exerciseId,
    position: position,
    plannedRestAfter: Value<int?>(plannedRestAfter?.inSeconds),
    performedAt: Value<DateTime?>(performedAt),
    isCompleted: Value<bool>(isCompleted),
    loadValue: Value<double?>(columns.load.value),
    loadUnit: Value<String?>(columns.load.unit),
    loadEntered: Value<String?>(columns.load.entered),
    repsValue: Value<double?>(columns.reps.value),
    repsUnit: Value<String?>(columns.reps.unit),
    repsEntered: Value<String?>(columns.reps.entered),
    durationValue: Value<double?>(columns.duration.value),
    durationUnit: Value<String?>(columns.duration.unit),
    durationEntered: Value<String?>(columns.duration.entered),
    distanceValue: Value<double?>(columns.distance.value),
    distanceUnit: Value<String?>(columns.distance.unit),
    distanceEntered: Value<String?>(columns.distance.entered),
    comment: Value<String?>(comment),
    side: Value<String?>(side?.name),
    rpe: Value<double?>(rpe),
    updatedAt: updatedAt,
  );
}

LoggedSetsCompanion _loggedSetValueCompanion(
  _LoggedSetColumns columns, {
  required DateTime updatedAt,
}) {
  return LoggedSetsCompanion(
    loadValue: Value<double?>(columns.load.value),
    loadUnit: Value<String?>(columns.load.unit),
    loadEntered: Value<String?>(columns.load.entered),
    repsValue: Value<double?>(columns.reps.value),
    repsUnit: Value<String?>(columns.reps.unit),
    repsEntered: Value<String?>(columns.reps.entered),
    durationValue: Value<double?>(columns.duration.value),
    durationUnit: Value<String?>(columns.duration.unit),
    durationEntered: Value<String?>(columns.duration.entered),
    distanceValue: Value<double?>(columns.distance.value),
    distanceUnit: Value<String?>(columns.distance.unit),
    distanceEntered: Value<String?>(columns.distance.entered),
    updatedAt: Value<DateTime>(updatedAt),
  );
}

Map<String, Object?>? _decodeImage(String? encoded) {
  if (encoded == null) {
    return null;
  }

  final decoded = jsonDecode(encoded) as Map<String, Object?>;
  return Map<String, Object?>.unmodifiable(decoded);
}

String _iso(DateTime value) => value.toUtc().toIso8601String();

/// Whether two stamps are the same once stored. Drift keeps a DateTime as whole
/// unix seconds here, and seed stamps can carry milliseconds, so a row read back
/// never equals its parsed seed stamp exactly. Comparing them directly would
/// rewrite and log those rows on every launch.
bool _sameStoredInstant(DateTime left, DateTime right) {
  return left.millisecondsSinceEpoch ~/ 1000 ==
      right.millisecondsSinceEpoch ~/ 1000;
}
