/// Pure resolution and expansion of a Workout Template's Prescriptions into
/// the exact ordered Sets a materialized Workout receives (ROUTINES.md
/// §1.3, §1.4, §3.2;;).
///
/// Materialize deliberately has no storage, UUID, or Activity Log concerns.
/// The only I/O this domain leaves to its caller is each exercise's
/// [RememberedSets] (its Last Session, docs/designs/exercise-memory.md).
/// Everything else (how Prescriptions become [PlannedBlock]s, how the
/// Planned Sets pair with memory by Set Ordinal, how Template Groups map to
/// Exercise Group member indexes) is a pure function, so the Dart client and
/// the TypeScript agent surface agree on it via golden vectors.
library;

import 'exercise_memory.dart';
import 'training_dimensions.dart';

/// The `schemaVersion` of `m34-plan-materialize.json` this module satisfies.
/// It moves with the vector file, its schema and the TypeScript runner.
const templateMaterializeGoldenSchemaVersion = 2;

/// How a materializing Prescription obtains its values.
enum MaterializePrescriptionMode { fixed, copyPrevious }

/// One Prescription about to materialize into Sets.
///
/// `targets` is required for [MaterializePrescriptionMode.fixed] and ignored
/// otherwise. A Template never supplies a load: any stored load in
/// `targets` is dropped, so the load always comes from the exercise's Last
/// Session (or stays absent when it was never performed).
final class MaterializePrescriptionInput {
  const MaterializePrescriptionInput({
    required this.mode,
    this.targets,
    required this.repeat,
    required this.restAfter,
  });

  final MaterializePrescriptionMode mode;
  final LoggedSet? targets;
  final int repeat;
  final Duration? restAfter;
}

/// One planned Exercise entry with its ordered Prescriptions and memory.
///
/// `dimensions` are the Exercise's current dimension ids; `memory` is its
/// Last Session for the Workout being materialized.
final class MaterializeExerciseInput {
  MaterializeExerciseInput({
    required this.exerciseId,
    required Iterable<DimensionId> dimensions,
    required this.memory,
    required Iterable<MaterializePrescriptionInput> prescriptions,
  })  : dimensions = List<DimensionId>.unmodifiable(dimensions),
        prescriptions =
            List<MaterializePrescriptionInput>.unmodifiable(prescriptions);

  final String exerciseId;
  final List<DimensionId> dimensions;
  final RememberedSets memory;
  final List<MaterializePrescriptionInput> prescriptions;
}

/// One Template Group about to materialize into an Exercise Group.
///
/// `memberExerciseIndexes` points at positions in the materialize request's
/// exercise list, mirroring [MaterializeExerciseInput] the same way capture
/// keeps groups pure by indexing rather than owning generated ids.
final class MaterializeGroupInput {
  MaterializeGroupInput({
    required this.name,
    required this.colorHex,
    required Iterable<int> memberExerciseIndexes,
  }) : memberExerciseIndexes = List<int>.unmodifiable(memberExerciseIndexes);

  final String name;
  final String colorHex;
  final List<int> memberExerciseIndexes;
}

/// One resolved Set ready to write, in materialize order.
final class MaterializedSet {
  const MaterializedSet({
    required this.values,
    required this.plannedRestAfter,
  });

  final LoggedSet values;
  final Duration? plannedRestAfter;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MaterializedSet &&
            other.values == values &&
            other.plannedRestAfter == plannedRestAfter;
  }

  @override
  int get hashCode => Object.hash(values, plannedRestAfter);
}

/// One materialized Exercise and its ordered resolved Sets.
final class MaterializedWorkoutExercise {
  MaterializedWorkoutExercise({
    required this.exerciseId,
    required Iterable<MaterializedSet> sets,
  }) : sets = List<MaterializedSet>.unmodifiable(sets);

  final String exerciseId;
  final List<MaterializedSet> sets;
}

/// One materialized Exercise Group and its member Exercise indexes.
final class MaterializedWorkoutGroup {
  MaterializedWorkoutGroup({
    required this.name,
    required this.colorHex,
    required Iterable<int> memberExerciseIndexes,
  }) : memberExerciseIndexes = List<int>.unmodifiable(memberExerciseIndexes);

  final String name;
  final String colorHex;
  final List<int> memberExerciseIndexes;
}

/// The complete materialized content for one new Workout.
final class MaterializedWorkoutPlan {
  MaterializedWorkoutPlan({
    required Iterable<MaterializedWorkoutExercise> exercises,
    required Iterable<MaterializedWorkoutGroup> groups,
  })  : exercises = List<MaterializedWorkoutExercise>.unmodifiable(exercises),
        groups = List<MaterializedWorkoutGroup>.unmodifiable(groups);

  final List<MaterializedWorkoutExercise> exercises;
  final List<MaterializedWorkoutGroup> groups;
}

/// Resolves and expands a Workout Template's ordered Exercises and Groups
/// into the exact Sets and Exercise Groups a materialized Workout receives.
///
/// Each exercise's Prescriptions become [PlannedBlock]s in Template order
/// (a fixed Prescription with its targets minus load, a copy-previous one
/// with none) and one [plannedValuesFor] call unrolls them, so each Planned
/// Set takes the target, else the Last Session Set of the same Set Ordinal,
/// else a placeholder (no load; `"0"` reps, seconds or kilometers). Template
/// notes never participate here — materialize never writes them.
MaterializedWorkoutPlan materializeTemplateContent({
  required Iterable<MaterializeExerciseInput> exercises,
  required Iterable<MaterializeGroupInput> groups,
}) {
  final exerciseList = List<MaterializeExerciseInput>.unmodifiable(exercises);
  return MaterializedWorkoutPlan(
    exercises: exerciseList.map(_materializeExercise),
    groups: groups.map(
      (group) => MaterializedWorkoutGroup(
        name: group.name,
        colorHex: group.colorHex,
        memberExerciseIndexes: group.memberExerciseIndexes,
      ),
    ),
  );
}

MaterializedWorkoutExercise _materializeExercise(
  MaterializeExerciseInput exercise,
) {
  final blocks = exercise.prescriptions.map((prescription) {
    return PlannedBlock(
      targets: _targetsFor(prescription),
      repeat: prescription.repeat,
      restAfter: prescription.restAfter,
    );
  }).toList(growable: false);
  final planned = plannedValuesFor(
    blocks: blocks,
    dimensions: exercise.dimensions,
    memory: exercise.memory,
  );
  return MaterializedWorkoutExercise(
    exerciseId: exercise.exerciseId,
    sets: planned.map(
      (set) => MaterializedSet(
        values: set.values,
        plannedRestAfter: set.restAfter,
      ),
    ),
  );
}

/// The block targets of [prescription]: a fixed Prescription's values with
/// any load dropped (a Template never supplies a load), or none.
LoggedSet? _targetsFor(MaterializePrescriptionInput prescription) {
  switch (prescription.mode) {
    case MaterializePrescriptionMode.fixed:
      final values = prescription.targets;
      if (values == null) {
        throw ArgumentError.value(
          prescription,
          'prescription',
          'A fixed Prescription requires targets.',
        );
      }
      return withoutLoad(values);
    case MaterializePrescriptionMode.copyPrevious:
      return null;
  }
}

/// [values] without its load dimension.
LoggedSet withoutLoad(LoggedSet values) {
  if (values.load == null) {
    return values;
  }
  final rest = values.values.values
      .where((value) => value.dimension != DimensionId.load)
      .toList(growable: false);
  return rest.isEmpty ? LoggedSet.completion() : LoggedSet.fromValues(rest);
}

/// Deterministic zero-value Set for an Exercise that has never been
/// performed. Every dimension entry is literally "0" in the Exercise's own
/// default units — materialize never fabricates a plausible value and never
/// leaves a copy-previous Prescription unresolved.
LoggedSet zeroLoggedSetFor({
  required List<DimensionId> dimensions,
  required TrainingUnit defaultLoadUnit,
}) {
  if (dimensions.isEmpty) {
    return LoggedSet.completion();
  }
  return LoggedSet.fromValues(
    dimensions.map((dimension) {
      final unit = switch (dimension) {
        DimensionId.load => defaultLoadUnit,
        DimensionId.reps => TrainingUnit.repetition,
        DimensionId.duration => TrainingUnit.second,
        DimensionId.distance => TrainingUnit.kilometer,
      };
      return SetDimensionValue(dimension: dimension, entered: '0', unit: unit);
    }),
  );
}
