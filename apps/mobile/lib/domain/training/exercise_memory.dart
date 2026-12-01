/// Exercise Memory: which earlier Sets an exercise remembers, and the values
/// each new Planned Set takes from the plan's targets and that memory.
///
/// **The Last Session rule.** For one exercise and the current Workout, the
/// Last Session is the most recent earlier Workout that holds a qualifying
/// Set of the exercise:
///
/// * a qualifying Set is not deleted, is completed, and carries exactly the
///   exercise's current dimension ids ([sameDimensionIds]), so a Set logged
///   under an older Exercise Type, or without a load on a load exercise, is
///   never remembered;
/// * an eligible Workout is not deleted, is not the current Workout, and
///   started strictly before it, comparing UTC instants truncated to whole
///   seconds (Drift stores seconds; the server stores milliseconds);
/// * the Template tier picks the latest eligible Workout linked to the
///   current Workout's Workout Template; the exercise tier, when there is no
///   Template Link or that tier finds nothing, picks the latest eligible
///   Workout of any kind; `none` only when both find nothing;
/// * a `startedAt` tie goes to the greater Workout id, by code unit;
/// * the Last Session Sets are that Workout's qualifying Sets in plan order:
///   `position`, then `id` by code unit.
///
/// Planned Set ordinal k pairs with Last Session Set k, or with the last one
/// when there are fewer. Each dimension then takes the block's target, else
/// the paired memory value as stored (unit and entered text unconverted),
/// else a placeholder: no load at all, and `"0"` reps, seconds or kilometers.
///
/// **Why the filtering lives here, not in SQL.** The app (Drift) and the
/// server (Postgres) both feed these functions, and the golden vector
/// `m45-exercise-memory` pins the result in Dart and TypeScript. Their
/// queries may filter only by exercise id, not deleted and completed, and
/// never order: SQLite and Postgres store timestamps at different precisions
/// and collate strings differently, so any ordering or tie-break done in SQL
/// could pick a different Last Session on each side. Everything that decides
/// the answer is here, where the vector checks it.
///
/// The app reads its candidates in steps
/// (`LoggedSetRepository.rememberSetsFor`), latest first by
/// [compareMemoryCandidateWorkoutsLatestFirst], and stops once
/// [rememberSets] answers; the read order is what makes that answer the one
/// over every candidate.
///
/// The TypeScript twin is `apps/server/src/exercise-memory.ts`. The design
/// record is `docs/designs/exercise-memory.md`, Technical Plan sections 1
/// and 2.
library;

import 'training_dimensions.dart';

/// The `schemaVersion` of `m45-exercise-memory.json` this module satisfies.
/// It moves with the vector file, its schema and the TypeScript runner.
const exerciseMemoryGoldenSchemaVersion = 1;

/// The Workout that memory is resolved for.
class MemoryWorkoutRef {
  const MemoryWorkoutRef({
    required this.id,
    required this.startedAt,
    required this.workoutTemplateId,
  });

  /// Null at materialize, before the Workout row exists.
  final String? id;
  final DateTime startedAt;

  /// The Workout Template of its active Template Link, if any.
  final String? workoutTemplateId;
}

/// An earlier Workout that might hold the exercise's Last Session.
class MemoryCandidateWorkout {
  const MemoryCandidateWorkout({
    required this.id,
    required this.startedAt,
    required this.deleted,
    required this.workoutTemplateId,
  });

  final String id;
  final DateTime startedAt;
  final bool deleted;

  /// From the Workout's Template Link that is not deleted, else null.
  final String? workoutTemplateId;
}

/// One Set of the exercise, as the memory query fetched it. The caller
/// passes only Sets of the one exercise memory is resolved for.
class MemoryCandidateSet {
  const MemoryCandidateSet({
    required this.id,
    required this.workoutId,
    required this.position,
    required this.deleted,
    required this.completed,
    required this.values,
  });

  final String id;
  final String workoutId;
  final int position;
  final bool deleted;
  final bool completed;
  final LoggedSet values;
}

/// Which tier found the Last Session.
enum MemoryTier {
  template,
  exercise,
  none,
}

/// The exercise's Last Session: its tier, its Workout, and its Sets.
class RememberedSets {
  const RememberedSets({
    required this.tier,
    required this.sourceWorkoutId,
    required this.sets,
  });

  /// No memory: the exercise has no Last Session.
  static const none = RememberedSets(
    tier: MemoryTier.none,
    sourceWorkoutId: null,
    sets: <LoggedSet>[],
  );

  final MemoryTier tier;
  final String? sourceWorkoutId;

  /// The Last Session Sets, in plan order.
  final List<LoggedSet> sets;
}

/// A run of Planned Sets with the same targets and rest: a Prescription, or
/// one untargeted block for Replace, an added exercise and Add round.
class PlannedBlock {
  const PlannedBlock({
    required this.targets,
    required this.repeat,
    required this.restAfter,
  });

  /// The plan's targets, or null when it gives none. A Template never
  /// supplies a load target: callers drop any stored load first.
  final LoggedSet? targets;
  final int repeat;
  final Duration? restAfter;
}

/// The values and rest of one Planned Set about to be created.
class PlannedSetValues {
  const PlannedSetValues({
    required this.values,
    required this.restAfter,
    this.placeholders = const <DimensionId>{},
  });

  final LoggedSet values;
  final Duration? restAfter;

  /// The dimensions in [values] that hold a placeholder (no target and no
  /// memory), not a planned or remembered value. The Training Screen shows
  /// these as empty fields; a remembered `"0"` is a real value and is not
  /// here (docs/designs/exercise-memory.md, Technical Plan section 3,
  /// step 2).
  final Set<DimensionId> placeholders;
}

/// The exercise's Last Session among [workouts] and [sets], for [current].
///
/// [dimensions] are the exercise's current dimension ids. [sets] must all
/// belong to the one exercise; a Set whose Workout is not in [workouts] is
/// ignored. The rule is in this library's docstring.
RememberedSets rememberSets({
  required MemoryWorkoutRef current,
  required List<DimensionId> dimensions,
  required Iterable<MemoryCandidateWorkout> workouts,
  required Iterable<MemoryCandidateSet> sets,
}) {
  final currentSecond = _epochSecond(current.startedAt);
  final qualifyingByWorkoutId = <String, List<MemoryCandidateSet>>{};
  // A long history shares a few value instances (the app parses each
  // distinct one once), so the dimension check runs once per instance.
  final matchesDimensions = Map<LoggedSet, bool>.identity();
  for (final set in sets) {
    if (set.deleted ||
        !set.completed ||
        !(matchesDimensions[set.values] ??=
            sameDimensionIds(set.values.dimensionIds, dimensions))) {
      continue;
    }
    (qualifyingByWorkoutId[set.workoutId] ??= <MemoryCandidateSet>[]).add(set);
  }

  final eligible = <MemoryCandidateWorkout>[
    for (final workout in workouts)
      if (!workout.deleted &&
          workout.id != current.id &&
          _epochSecond(workout.startedAt) < currentSecond &&
          qualifyingByWorkoutId.containsKey(workout.id))
        workout,
  ];

  MemoryCandidateWorkout? latest(Iterable<MemoryCandidateWorkout> pool) {
    MemoryCandidateWorkout? best;
    for (final workout in pool) {
      if (best == null || _isLater(workout, best)) {
        best = workout;
      }
    }
    return best;
  }

  var tier = MemoryTier.template;
  final templateId = current.workoutTemplateId;
  var chosen = templateId == null
      ? null
      : latest(eligible.where((w) => w.workoutTemplateId == templateId));
  if (chosen == null) {
    tier = MemoryTier.exercise;
    chosen = latest(eligible);
  }
  if (chosen == null) {
    return RememberedSets.none;
  }

  final lastSessionSets = qualifyingByWorkoutId[chosen.id]!
    ..sort(compareMemoryCandidateSetsInPlanOrder);
  return RememberedSets(
    tier: tier,
    sourceWorkoutId: chosen.id,
    sets: List<LoggedSet>.unmodifiable(
      lastSessionSets.map((set) => set.values),
    ),
  );
}

/// The values of each Planned Set that [blocks] unroll to, for an exercise
/// with [dimensions], paired with [memory] by Set Ordinal from
/// [firstOrdinal].
///
/// Each dimension takes the block's target, else the paired memory value
/// unconverted, else a placeholder: load is absent, and reps, duration and
/// distance are `"0"` in repetition, second and kilometer.
List<PlannedSetValues> plannedValuesFor({
  required List<PlannedBlock> blocks,
  required List<DimensionId> dimensions,
  required RememberedSets memory,
  int firstOrdinal = 1,
}) {
  if (firstOrdinal < 1) {
    throw ArgumentError.value(
      firstOrdinal,
      'firstOrdinal',
      'A Set Ordinal starts at 1.',
    );
  }

  final planned = <PlannedSetValues>[];
  var ordinal = firstOrdinal;
  for (final block in blocks) {
    if (block.repeat < 0) {
      throw ArgumentError.value(
        block.repeat,
        'repeat',
        'A block cannot repeat a negative number of times.',
      );
    }
    for (var index = 0; index < block.repeat; index += 1) {
      final paired = _pairedMemorySet(memory, ordinal);
      final values = <SetDimensionValue>[];
      final placeholders = <DimensionId>{};
      for (final dimension in dimensions) {
        var value =
            block.targets?.valueFor(dimension) ?? paired?.valueFor(dimension);
        if (value == null) {
          value = _placeholderFor(dimension);
          if (value != null) {
            placeholders.add(dimension);
          }
        }
        if (value != null) {
          values.add(value);
        }
      }
      planned.add(
        PlannedSetValues(
          values: values.isEmpty
              ? LoggedSet.completion()
              : LoggedSet.fromValues(values),
          restAfter: block.restAfter,
          placeholders: Set<DimensionId>.unmodifiable(placeholders),
        ),
      );
      ordinal += 1;
    }
  }
  return List<PlannedSetValues>.unmodifiable(planned);
}

/// The Last Session Set that Set Ordinal [ordinal] pairs with: element
/// `ordinal - 1`, else the last one; null with no memory.
LoggedSet? _pairedMemorySet(RememberedSets memory, int ordinal) {
  if (memory.tier == MemoryTier.none || memory.sets.isEmpty) {
    return null;
  }
  final index = ordinal - 1;
  return index < memory.sets.length ? memory.sets[index] : memory.sets.last;
}

/// The placeholder for a dimension with no target and no memory. Load has
/// none: 0 kg is a real load, so an unknown load stays absent.
SetDimensionValue? _placeholderFor(DimensionId dimension) {
  return switch (dimension) {
    DimensionId.load => null,
    DimensionId.reps => const SetDimensionValue(
        dimension: DimensionId.reps,
        entered: '0',
        unit: TrainingUnit.repetition,
      ),
    DimensionId.duration => const SetDimensionValue(
        dimension: DimensionId.duration,
        entered: '0',
        unit: TrainingUnit.second,
      ),
    DimensionId.distance => const SetDimensionValue(
        dimension: DimensionId.distance,
        entered: '0',
        unit: TrainingUnit.kilometer,
      ),
  };
}

/// Orders candidate Workouts latest first, by the same rule [rememberSets]
/// uses to pick the latest: `startedAt` in whole UTC seconds, then the
/// greater id, by code unit. A caller that reads candidates in steps reads
/// them in this order, so every Workout later than the one picked has been
/// read.
int compareMemoryCandidateWorkoutsLatestFirst(
  MemoryCandidateWorkout a,
  MemoryCandidateWorkout b,
) {
  final bySecond = _epochSecond(b.startedAt).compareTo(
    _epochSecond(a.startedAt),
  );
  return bySecond != 0 ? bySecond : b.id.compareTo(a.id);
}

/// Whether [a] is later than [b]: by `startedAt` in whole UTC seconds, then
/// by the greater id, by code unit.
bool _isLater(MemoryCandidateWorkout a, MemoryCandidateWorkout b) =>
    compareMemoryCandidateWorkoutsLatestFirst(a, b) < 0;

/// [instant] as whole UTC seconds since the epoch, rounded down.
int _epochSecond(DateTime instant) {
  final micros = instant.toUtc().microsecondsSinceEpoch;
  return (micros - micros % Duration.microsecondsPerSecond) ~/
      Duration.microsecondsPerSecond;
}
