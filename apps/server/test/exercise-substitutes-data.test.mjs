// Checks the committed Exercise Substitutes data (docs/designs/exercise-substitutes.md,
// "What CI checks"). The shipped file's equality with a fresh build is
// `node tools/exercise-substitutes/build.mjs --check`, run by the contract job,
// and is not repeated here.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

import {
  ACCEPTED_MODEL_DIGEST,
  parseLabels,
  parseRatings,
  questionHash,
} from "../../../tools/exercise-substitutes/lib.mjs";

function readRepoFile(path) {
  return readFileSync(new URL(`../../../${path}`, import.meta.url), "utf8");
}

const LABELS_PATH = "tools/data/exercise-substitutes/attribute-labels.ndjson";
const RATINGS_PATH = "tools/data/exercise-substitutes/ratings.csv";
const SEED_PATH = "apps/mobile/assets/seeds/platform_exercises.json";

// The paragraph item 15 of the spec adds to the library's licence notice and
// to THIRD_PARTY_DATA.md. Compared with whitespace collapsed, so either file
// may wrap it differently.
const SUBSTITUTES_LICENCE_PARAGRAPH =
  "The Exercise Substitutes data, `platform_exercise_substitutes.json` and " +
  "`tools/data/exercise-substitutes/attribute-labels.ndjson`, is part of the " +
  "CC-BY-SA 4.0 library data. It is derived from the Platform Exercise Library and " +
  "wger exercise text, with attribute labels by the Clef decision model (Apache 2.0, " +
  "run locally).";

function collapseWhitespace(text) {
  return text.replace(/\s+/g, " ");
}

// As the server's catalog normalizes names for shadowing (loadCatalogForUser
// in apps/server/src/agent-catalog.ts): trimmed, lowercased (en-US), inner whitespace
// collapsed to one space.
function normalizeName(name) {
  return name.trim().toLocaleLowerCase("en-US").replace(/\s+/g, " ");
}

test("attribute labels parse and carry the current question hash and the accepted model digest", () => {
  const { header } = parseLabels(readRepoFile(LABELS_PATH));
  assert.equal(header.questionHash, questionHash());
  assert.equal(
    typeof ACCEPTED_MODEL_DIGEST,
    "string",
    "ACCEPTED_MODEL_DIGEST is set once the acceptance check passes",
  );
  assert.equal(header.modelDigest, ACCEPTED_MODEL_DIGEST);
});

test("ratings parse", () => {
  const ratings = parseRatings(readRepoFile(RATINGS_PATH));
  assert.ok(ratings.length > 0, "ratings.csv holds rated pairs");
});

test("Platform Library names are unique after normalizing", () => {
  const seed = JSON.parse(readRepoFile(SEED_PATH));
  const seen = new Map();
  const repeated = [];
  for (const exercise of seed.exercises) {
    const key = normalizeName(exercise.name);
    if (seen.has(key)) {
      repeated.push(`${seen.get(key)} and ${exercise.id}: "${key}"`);
    } else {
      seen.set(key, exercise.id);
    }
  }
  assert.deepEqual(repeated, []);
});

test("the licence notice and THIRD_PARTY_DATA.md name the Substitutes data", () => {
  for (const path of [
    "apps/mobile/assets/seeds/platform_exercises.LICENSE.md",
    "THIRD_PARTY_DATA.md",
  ]) {
    assert.ok(
      collapseWhitespace(readRepoFile(path)).includes(SUBSTITUTES_LICENCE_PARAGRAPH),
      `${path} contains the Exercise Substitutes paragraph`,
    );
  }
});
