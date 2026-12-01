// Exercise Memory (docs/designs/exercise-memory.md, Technical Plan sections 1
// and 2): which earlier Sets an exercise remembers, and the values each new
// Planned Set takes from the plan's targets and that memory. The TypeScript
// twin of apps/mobile/lib/domain/training/exercise_memory.dart, pinned with it
// by packages/golden-vectors/vectors/m45-exercise-memory.json, so an agent
// materialize and an app materialize write the same Planned Sets.
//
// The Last Session rule:
// - a qualifying Set is not deleted, is completed, and carries exactly the
//   exercise's current dimension ids;
// - an eligible Workout is not deleted, is not the current Workout, started
//   strictly before it (UTC instants truncated to whole seconds: Drift stores
//   seconds, Postgres milliseconds), and holds a qualifying Set;
// - the Template tier picks the latest eligible Workout of the current
//   Workout's Workout Template; the exercise tier, when there is no Template
//   Link or that tier finds nothing, the latest eligible Workout of any kind;
//   "none" only when both find nothing;
// - a startedAt tie goes to the greater Workout id, by code unit;
// - the Last Session Sets are that Workout's qualifying Sets in plan order:
//   position, then id by code unit.
//
// Why the filtering lives here and not in SQL: the query that feeds this
// module may filter only by exercise id, not deleted and completed, and never
// orders. SQLite and Postgres differ in timestamp precision and string
// collation, so an order or tie-break in SQL could pick a different Last
// Session on each side. Strings are compared by code unit, never with
// localeCompare.

export type MemoryDimensionId = "load" | "reps" | "duration" | "distance";

export type MemoryTrainingUnit =
  | "kilogram"
  | "pound"
  | "repetition"
  | "second"
  | "kilometer"
  | "mile";

export type MemoryDimensionValue = {
  entered: string;
  unit: MemoryTrainingUnit;
};

/** A Set's values, keyed by dimension; an absent dimension has no key. */
export type MemoryValues = Partial<
  Record<MemoryDimensionId, MemoryDimensionValue>
>;

/** The `schemaVersion` of m45-exercise-memory.json this module satisfies. */
export const EXERCISE_MEMORY_GOLDEN_SCHEMA_VERSION = 1;

/** The Workout memory is resolved for. `id` is null at materialize. */
export type MemoryWorkoutRef = {
  id: string | null;
  startedAt: Date;
  workoutTemplateId: string | null;
};

export type MemoryCandidateWorkout = {
  id: string;
  startedAt: Date;
  deleted: boolean;
  /** From the Workout's Template Link that is not deleted, else null. */
  workoutTemplateId: string | null;
};

/** One Set of the one exercise memory is resolved for. */
export type MemoryCandidateSet = {
  id: string;
  workoutId: string;
  position: number;
  deleted: boolean;
  completed: boolean;
  values: MemoryValues;
};

export type MemoryTier = "template" | "exercise" | "none";

export type RememberedSets = {
  tier: MemoryTier;
  sourceWorkoutId: string | null;
  /** The Last Session Sets, in plan order. */
  sets: MemoryValues[];
};

/**
 * A run of Planned Sets with the same targets and rest. A Template never
 * supplies a load target: callers drop any stored load first.
 */
export type PlannedBlock = {
  targets: MemoryValues | null;
  repeat: number;
  restAfterSeconds: number | null;
};

export type PlannedSetValues = {
  values: MemoryValues;
  restAfterSeconds: number | null;
};

const DIMENSION_ORDER: readonly MemoryDimensionId[] = [
  "load",
  "reps",
  "duration",
  "distance",
];

/**
 * The exercise's Last Session among `workouts` and `sets`, for `current`.
 * `dimensions` are the exercise's current dimension ids. A Set whose Workout
 * is not in `workouts` is ignored.
 */
export function rememberSets(input: {
  current: MemoryWorkoutRef;
  dimensions: readonly MemoryDimensionId[];
  workouts: readonly MemoryCandidateWorkout[];
  sets: readonly MemoryCandidateSet[];
}): RememberedSets {
  const currentSecond = epochSecond(input.current.startedAt);
  const qualifyingByWorkoutId = new Map<string, MemoryCandidateSet[]>();
  for (const set of input.sets) {
    if (
      set.deleted ||
      !set.completed ||
      !sameDimensionIds(dimensionIdsOf(set.values), input.dimensions)
    ) {
      continue;
    }
    const list = qualifyingByWorkoutId.get(set.workoutId);
    if (list === undefined) {
      qualifyingByWorkoutId.set(set.workoutId, [set]);
    } else {
      list.push(set);
    }
  }

  const eligible = input.workouts.filter(
    (workout) =>
      !workout.deleted &&
      workout.id !== input.current.id &&
      epochSecond(workout.startedAt) < currentSecond &&
      qualifyingByWorkoutId.has(workout.id),
  );

  let tier: MemoryTier = "template";
  const templateId = input.current.workoutTemplateId;
  let chosen =
    templateId === null
      ? null
      : latest(eligible.filter((w) => w.workoutTemplateId === templateId));
  if (chosen === null) {
    tier = "exercise";
    chosen = latest(eligible);
  }
  if (chosen === null) {
    return { tier: "none", sourceWorkoutId: null, sets: [] };
  }

  const lastSessionSets = [...qualifyingByWorkoutId.get(chosen.id)!].sort(
    compareMemoryCandidateSetsInPlanOrder,
  );
  return {
    tier,
    sourceWorkoutId: chosen.id,
    sets: lastSessionSets.map((set) => set.values),
  };
}

/**
 * The values of each Planned Set that `blocks` unroll to, paired with
 * `memory` by Set Ordinal from `firstOrdinal`. Each dimension takes the
 * block's target, else the paired memory value unconverted, else a
 * placeholder: no load, and "0" reps, seconds or kilometers.
 */
export function plannedValuesFor(input: {
  blocks: readonly PlannedBlock[];
  dimensions: readonly MemoryDimensionId[];
  memory: RememberedSets;
  firstOrdinal?: number;
}): PlannedSetValues[] {
  const firstOrdinal = input.firstOrdinal ?? 1;
  if (!Number.isInteger(firstOrdinal) || firstOrdinal < 1) {
    throw new RangeError("A Set Ordinal starts at 1.");
  }

  const planned: PlannedSetValues[] = [];
  let ordinal = firstOrdinal;
  for (const block of input.blocks) {
    if (!Number.isInteger(block.repeat) || block.repeat < 0) {
      throw new RangeError(
        "A block cannot repeat a negative number of times.",
      );
    }
    for (let index = 0; index < block.repeat; index += 1) {
      const paired = pairedMemorySet(input.memory, ordinal);
      const values: MemoryValues = {};
      for (const dimension of input.dimensions) {
        const value =
          block.targets?.[dimension] ??
          paired?.[dimension] ??
          placeholderFor(dimension);
        if (value !== null) {
          values[dimension] = { entered: value.entered, unit: value.unit };
        }
      }
      planned.push({ values, restAfterSeconds: block.restAfterSeconds });
      ordinal += 1;
    }
  }
  return planned;
}

/** Plan order: position, then id by code unit. */
export function compareMemoryCandidateSetsInPlanOrder(
  a: MemoryCandidateSet,
  b: MemoryCandidateSet,
): number {
  if (a.position !== b.position) {
    return a.position < b.position ? -1 : 1;
  }
  return compareByCodeUnit(a.id, b.id);
}

/** Whether `left` and `right` name exactly the same dimensions. */
export function sameDimensionIds(
  left: readonly MemoryDimensionId[],
  right: readonly MemoryDimensionId[],
): boolean {
  if (left.length !== right.length) {
    return false;
  }
  const expected = new Set(right);
  return (
    expected.size === right.length &&
    left.every((dimension) => expected.has(dimension))
  );
}

function pairedMemorySet(
  memory: RememberedSets,
  ordinal: number,
): MemoryValues | null {
  if (memory.tier === "none" || memory.sets.length === 0) {
    return null;
  }
  const index = ordinal - 1;
  return index < memory.sets.length
    ? memory.sets[index]!
    : memory.sets[memory.sets.length - 1]!;
}

function placeholderFor(
  dimension: MemoryDimensionId,
): MemoryDimensionValue | null {
  switch (dimension) {
    case "load":
      return null;
    case "reps":
      return { entered: "0", unit: "repetition" };
    case "duration":
      return { entered: "0", unit: "second" };
    case "distance":
      return { entered: "0", unit: "kilometer" };
  }
}

function dimensionIdsOf(values: MemoryValues): MemoryDimensionId[] {
  return DIMENSION_ORDER.filter((dimension) => values[dimension] !== undefined);
}

function latest(
  pool: readonly MemoryCandidateWorkout[],
): MemoryCandidateWorkout | null {
  let best: MemoryCandidateWorkout | null = null;
  for (const workout of pool) {
    if (best === null || isLater(workout, best)) {
      best = workout;
    }
  }
  return best;
}

function isLater(a: MemoryCandidateWorkout, b: MemoryCandidateWorkout) {
  const aSecond = epochSecond(a.startedAt);
  const bSecond = epochSecond(b.startedAt);
  if (aSecond !== bSecond) {
    return aSecond > bSecond;
  }
  return compareByCodeUnit(a.id, b.id) > 0;
}

function compareByCodeUnit(left: string, right: string): number {
  if (left === right) {
    return 0;
  }
  return left < right ? -1 : 1;
}

/** Whole UTC seconds since the epoch, rounded down. */
function epochSecond(instant: Date): number {
  const millis = instant.getTime();
  if (Number.isNaN(millis)) {
    throw new RangeError("A memory timestamp must be a valid instant.");
  }
  return Math.floor(millis / 1000);
}
