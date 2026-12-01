#!/usr/bin/env node
// Ranks every Platform Library exercise's Substitutes from the committed
// labels and ratings, and writes the shipped file and the build report.
//
//   node tools/exercise-substitutes/build.mjs [--labels <path>] [--report <path>] [--check]
//
// Reads apps/mobile/assets/seeds/platform_exercises.json, the labels
// (tools/data/exercise-substitutes/attribute-labels.ndjson, or --labels) and
// tools/data/exercise-substitutes/ratings.csv (none yet means no ratings).
// Writes apps/mobile/assets/seeds/platform_exercise_substitutes.json and
// build/exercise-substitutes/report.txt (or --report).
//
// --check writes nothing, and exits 1 when the shipped file is missing or
// differs from what this would write, or when the labels were made by a model
// other than ACCEPTED_MODEL_DIGEST. CI runs it, which, with the unit tests of
// lib.mjs, is what checks every ranking rule.
//
// Exit status: 0 done, 1 labels not usable or the check failed, 64 usage,
// 65 a data file that does not parse, 66 no labels file.
//
// No network and no wger checkout: it runs anywhere. See
// docs/designs/exercise-substitutes.md, item 4.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

import {
  ACCEPTED_MODEL_DIGEST,
  buildReport,
  parseLabels,
  parseRatings,
  questionHash,
  rankSubstitutes,
  serializeSubstitutes,
} from "./lib.mjs";

const repoRoot = fileURLToPath(new URL("../../", import.meta.url));
const seedPath = resolve(
  repoRoot,
  "apps/mobile/assets/seeds/platform_exercises.json",
);
const shippedPath = resolve(
  repoRoot,
  "apps/mobile/assets/seeds/platform_exercise_substitutes.json",
);
const defaultLabelsPath = resolve(
  repoRoot,
  "tools/data/exercise-substitutes/attribute-labels.ndjson",
);
const ratingsPath = resolve(repoRoot, "tools/data/exercise-substitutes/ratings.csv");
const defaultReportPath = resolve(repoRoot, "build/exercise-substitutes/report.txt");

const USAGE = `Usage:
  node tools/exercise-substitutes/build.mjs [--labels <path>] [--report <path>] [--check]`;

const LABEL_COMMAND = "node tools/exercise-substitutes/label.mjs --ollama <url>";
const BUILD_COMMAND = "node tools/exercise-substitutes/build.mjs";

const EXIT_DONE = 0;
const EXIT_FAILED = 1;
const EXIT_USAGE = 64;
const EXIT_BAD_DATA = 65;
const EXIT_NO_INPUT = 66;

class Exit extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function run(args) {
  const options = parseOptions(args);
  if (options == null) {
    throw new Exit(EXIT_USAGE, USAGE);
  }
  const labelsPath = resolve(options.get("--labels") ?? defaultLabelsPath);
  const reportPath = resolve(options.get("--report") ?? defaultReportPath);
  const check = options.has("--check");

  const seed = parseFile(seedPath, JSON.parse);
  if (!existsSync(labelsPath)) {
    throw new Exit(
      EXIT_NO_INPUT,
      `No labels at ${shown(labelsPath)}: run ${LABEL_COMMAND} first.`,
    );
  }
  const { header, labels } = parseFile(labelsPath, parseLabels);
  // Only a labels file under the current question is usable. Ranking on none
  // would write empty lists, so a stale file stops the build instead.
  const currentQuestionHash = questionHash();
  if (header.questionHash !== currentQuestionHash) {
    throw new Exit(
      EXIT_FAILED,
      `${shown(labelsPath)} was labelled under question hash ${header.questionHash}, ` +
        `but the question is now ${currentQuestionHash}: run ${LABEL_COMMAND} again.`,
    );
  }
  const ratings = existsSync(ratingsPath)
    ? parseFile(ratingsPath, parseRatings)
    : [];

  const shipped = serializeSubstitutes(
    rankSubstitutes(seed.exercises, labels, ratings, seed.exercise_redirects ?? [], {
      applyCorrections: true,
    }),
  );

  if (check) {
    return runCheck({ shipped, header, labelsPath });
  }

  writeFileSync(shippedPath, shipped);
  mkdirSync(dirname(reportPath), { recursive: true });
  writeFileSync(reportPath, buildReport({ seed, labels, ratings, header }));
  process.stdout.write(
    `Wrote ${shown(shippedPath)} and ${shown(reportPath)}.\n`,
  );
  return EXIT_DONE;
}

/** Every problem `--check` finds, each naming its fix; exit 1 on any. */
function runCheck({ shipped, header, labelsPath }) {
  const problems = [];
  if (!existsSync(shippedPath)) {
    problems.push(
      `${shown(shippedPath)} is missing: run ${BUILD_COMMAND} and commit it.`,
    );
  } else if (readFileSync(shippedPath, "utf8") !== shipped) {
    problems.push(
      `${shown(shippedPath)} differs from a fresh build of the seed, labels and ` +
        `ratings: run ${BUILD_COMMAND} and commit it.`,
    );
  }
  if (header.modelDigest !== ACCEPTED_MODEL_DIGEST) {
    problems.push(
      `${shown(labelsPath)} was labelled by model digest ${header.modelDigest}, ` +
        `but ACCEPTED_MODEL_DIGEST in tools/exercise-substitutes/lib.mjs is ` +
        `${ACCEPTED_MODEL_DIGEST}: label again with the accepted Clef build, or ` +
        "run the acceptance check on this one and set ACCEPTED_MODEL_DIGEST to " +
        "its digest (docs/designs/exercise-substitutes.md, \"The acceptance check\").",
    );
  }
  if (problems.length === 0) {
    process.stdout.write(`${shown(shippedPath)} is up to date.\n`);
    return EXIT_DONE;
  }
  process.stderr.write(`${problems.join("\n")}\n`);
  return EXIT_FAILED;
}

/** `--labels`/`--report` with a value, `--check`; `null` for anything else. */
function parseOptions(args) {
  const values = new Map();
  for (let i = 0; i < args.length; i += 1) {
    const [name, ...inline] = args[i].split("=");
    if (values.has(name)) {
      return null;
    }
    if (name === "--check" && inline.length === 0) {
      values.set(name, true);
      continue;
    }
    if (name !== "--labels" && name !== "--report") {
      return null;
    }
    const value =
      inline.length > 0
        ? inline.join("=")
        : i + 1 < args.length && !args[i + 1].startsWith("--")
          ? args[++i]
          : null;
    if (value == null || value === "") {
      return null;
    }
    values.set(name, value);
  }
  return values;
}

/** A file that does not parse exits 65, naming the path. */
function parseFile(path, parse) {
  if (!existsSync(path)) {
    throw new Exit(EXIT_NO_INPUT, `No file at ${shown(path)}.`);
  }
  try {
    return parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Exit(EXIT_BAD_DATA, `${shown(path)}: ${error.message}`);
  }
}

/** A path relative to the repository root when it is inside it. */
function shown(path) {
  const inRepo = relative(repoRoot, path);
  return inRepo.startsWith("..") ? path : inRepo;
}

// Last, so everything above is initialized before it runs.
try {
  process.exitCode = run(process.argv.slice(2));
} catch (error) {
  if (!(error instanceof Exit)) {
    throw error;
  }
  process.stderr.write(`${error.message}\n`);
  process.exitCode = error.status;
}
