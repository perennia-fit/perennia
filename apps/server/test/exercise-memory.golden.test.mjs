import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

import {
  EXERCISE_MEMORY_GOLDEN_SCHEMA_VERSION,
  plannedValuesFor,
  rememberSets
} from "../src/exercise-memory.ts";

// Moves with the vector file's `schemaVersion`, its schema's constant and the
// app runner's (apps/mobile/test/domain/exercise_memory_golden_test.dart): an
// incompatible case-shape change bumps all of them together.
const EXERCISE_MEMORY_SCHEMA_VERSION = 1;

// The app runs the same file, so an agent materialize and an app materialize
// remember the same Sets and write the same Planned Sets.
test("exercise memory matches the shared M45 golden vectors", async () => {
  const vector = JSON.parse(
    await readFile(
      new URL(
        "../../../packages/golden-vectors/vectors/m45-exercise-memory.json",
        import.meta.url
      ),
      "utf8"
    )
  );

  assert.equal(vector.name, "m45-exercise-memory");
  assert.equal(vector.domain, "exercise-memory");
  assert.equal(vector.schemaVersion, EXERCISE_MEMORY_SCHEMA_VERSION);
  assert.equal(EXERCISE_MEMORY_GOLDEN_SCHEMA_VERSION, EXERCISE_MEMORY_SCHEMA_VERSION);
  assert.equal(vector.schema, "m45-exercise-memory.schema.json");
  assert.ok(vector.cases.length > 0);

  for (const vectorCase of vector.cases) {
    const { input } = vectorCase;
    const memory = rememberSets({
      current: { ...input.current, startedAt: new Date(input.current.startedAt) },
      dimensions: input.exercise.dimensions,
      workouts: input.workouts.map((workout) => ({
        ...workout,
        startedAt: new Date(workout.startedAt)
      })),
      // A Set's `side` is deliberately dropped: memory pairs without regard to it.
      sets: input.sets.map(({ side: _side, ...set }) => set)
    });
    const planned = plannedValuesFor({
      blocks: input.blocks,
      dimensions: input.exercise.dimensions,
      memory,
      firstOrdinal: input.firstOrdinal
    });

    assert.deepEqual(
      { rememberedSets: memory, plannedSetValues: planned },
      vectorCase.expected,
      vectorCase.name
    );
  }
});

test("exercise memory rejects a Set Ordinal below 1", () => {
  assert.throws(
    () =>
      plannedValuesFor({
        blocks: [],
        dimensions: [],
        memory: { tier: "none", sourceWorkoutId: null, sets: [] },
        firstOrdinal: 0
      }),
    RangeError
  );
});
