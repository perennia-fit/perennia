#!/usr/bin/env node
// Generates the server-side Platform Exercise Library seed module from the
// SAME bundled artifacts the app uses:
//   apps/mobile/assets/seeds/platform_exercises.json (the wger seed)
//   apps/mobile/assets/seeds/platform_exercise_substitutes.json (the
//     Substitute lists, written by tools/exercise-substitutes/build.mjs)
//
// The production server image only copies apps/server (see Dockerfile), so the
// mobile asset never ships alongside the server. To keep the Platform Library
// available server-side without a runtime cross-package file read, we emit a
// committed TypeScript module that compiles into dist/ as part of the module
// graph. The generator keeps ONLY the fields the agent catalog needs (id, name,
// dimension_ids, category_id, equipment_ids, focus_ids) plus categories and the
// starter Focuses, and the Substitute lists as they are — the heavy
// per-record source_attribution/license metadata is dropped. Re-run and commit
// the output whenever the mobile seed changes; a drift check guards it in CI.
//
// Usage: node tools/generate-server-platform-exercise-seed.mjs [--check]

import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const repoRoot = new URL("../", import.meta.url);
const seedUrl = new URL(
  "apps/mobile/assets/seeds/platform_exercises.json",
  repoRoot
);
const substitutesUrl = new URL(
  "apps/mobile/assets/seeds/platform_exercise_substitutes.json",
  repoRoot
);
const outputUrl = new URL(
  "apps/server/src/data/platform-exercise-seed.generated.ts",
  repoRoot
);

const SUBSTITUTES_FORMAT = "perennia-exercise-substitutes";
const SUBSTITUTES_FORMAT_VERSION = 1;

function fail(message) {
  console.error(message);
  process.exit(1);
}

// Reads the shipped Substitute lists. The file is written by
// tools/exercise-substitutes/build.mjs from the seed, the attribute labels and
// the ratings; the server carries the lists unchanged, keys in file order.
function readSubstitutes() {
  const path = fileURLToPath(substitutesUrl);
  if (!existsSync(substitutesUrl)) {
    fail(
      `Missing ${path}.\nBuild it with: node tools/exercise-substitutes/build.mjs`
    );
  }
  const file = JSON.parse(readFileSync(substitutesUrl, "utf8"));
  if (
    file === null ||
    typeof file !== "object" ||
    file.format !== SUBSTITUTES_FORMAT ||
    file.formatVersion !== SUBSTITUTES_FORMAT_VERSION
  ) {
    fail(
      `${path}: expected format "${SUBSTITUTES_FORMAT}" formatVersion ${SUBSTITUTES_FORMAT_VERSION}, ` +
        `found ${JSON.stringify(file?.format)} formatVersion ${JSON.stringify(file?.formatVersion)}.\n` +
        "Rebuild it with: node tools/exercise-substitutes/build.mjs"
    );
  }
  const substitutes = file.substitutes;
  if (substitutes === null || typeof substitutes !== "object" || Array.isArray(substitutes)) {
    fail(`${path}: "substitutes" must be an object of exercise id to id list.`);
  }
  for (const [id, list] of Object.entries(substitutes)) {
    if (!Array.isArray(list) || list.some((entry) => typeof entry !== "string")) {
      fail(`${path}: the list of ${id} must be an array of exercise ids.`);
    }
  }
  return substitutes;
}

function build() {
  const seed = JSON.parse(readFileSync(seedUrl, "utf8"));
  const substitutes = readSubstitutes();

  const categories = (seed.categories ?? []).map((category) => ({
    id: String(category.id),
    name: String(category.name)
  }));

  // Starter Focuses carry fixed ids shared with every device, so the agent
  // surface can resolve and validate a Focus reference without a synced row.
  const focuses = (seed.focuses ?? []).map((focus) => ({
    id: String(focus.id),
    name: String(focus.name),
    sortOrder: Number(focus.sort_order)
  }));

  const exercises = (seed.exercises ?? []).map((exercise) => ({
    id: String(exercise.id),
    name: String(exercise.name),
    dimensionIds: (exercise.dimension_ids ?? []).map(String),
    categoryId:
      exercise.category_id === null || exercise.category_id === undefined
        ? null
        : String(exercise.category_id),
    equipmentIds: (exercise.equipment_ids ?? []).map(String),
    focusIds: (exercise.focus_ids ?? []).map(String)
  }));
  const redirects = (seed.exercise_redirects ?? []).map((redirect) => ({
    fromExerciseId: String(redirect.from_exercise_id),
    toExerciseId: String(redirect.to_exercise_id)
  }));

  const header = `// GENERATED FILE — do not edit by hand.
// Regenerate with: node tools/generate-server-platform-exercise-seed.mjs
//
// Sources: apps/mobile/assets/seeds/platform_exercises.json (wger) and
// apps/mobile/assets/seeds/platform_exercise_substitutes.json (the Substitute
// lists, built by tools/exercise-substitutes/build.mjs).
// Only the fields the agent Exercise catalog needs are retained; the Platform
// Library is derived identically to the app (loadMode "added", recordProfile via
// defaultRecordProfileFor). Keep this in sync with the mobile seed — the
// server contract-drift gate re-runs the generator and diffs the result.

import type { DimensionId } from "../analytics/exercise-analytics.js";

export type PlatformSeedCategory = {
  id: string;
  name: string;
};

export type PlatformSeedFocus = {
  id: string;
  name: string;
  sortOrder: number;
};

export type PlatformSeedExercise = {
  id: string;
  name: string;
  dimensionIds: DimensionId[];
  categoryId: string | null;
  equipmentIds: string[];
  focusIds: string[];
};

export type PlatformSeedExerciseRedirect = {
  fromExerciseId: string;
  toExerciseId: string;
};

export const PLATFORM_EXERCISE_SEED_CATEGORIES: readonly PlatformSeedCategory[] =
`;

  const body =
    header +
    JSON.stringify(categories, null, 2) +
    ";\n\nexport const PLATFORM_EXERCISE_SEED_FOCUSES: readonly PlatformSeedFocus[] =\n" +
    JSON.stringify(focuses, null, 2) +
    ";\n\nexport const PLATFORM_EXERCISE_SEED_EXERCISES: readonly PlatformSeedExercise[] =\n" +
    JSON.stringify(exercises, null, 2) +
    ";\n\nexport const PLATFORM_EXERCISE_SEED_REDIRECTS: readonly PlatformSeedExerciseRedirect[] =\n" +
    JSON.stringify(redirects, null, 2) +
    ";\n\nexport const PLATFORM_EXERCISE_SEED_SUBSTITUTES: Readonly<Record<string, readonly string[]>> =\n" +
    JSON.stringify(substitutes, null, 2) +
    ";\n";

  return body;
}

function main() {
  const check = process.argv.includes("--check");
  const generated = build();

  if (check) {
    const existing = readFileSync(outputUrl, "utf8");
    if (existing !== generated) {
      console.error(
        `Server Platform Exercise seed is stale. Run:\n  node ${fileURLToPath(new URL("generate-server-platform-exercise-seed.mjs", import.meta.url))}`
      );
      process.exit(1);
    }
    console.log("Server Platform Exercise seed is up to date.");
    return;
  }

  writeFileSync(outputUrl, generated);
  console.log(`Wrote ${fileURLToPath(outputUrl)}`);
}

main();
