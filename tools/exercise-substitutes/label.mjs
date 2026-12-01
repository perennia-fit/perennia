#!/usr/bin/env node
// Asks Clef, through a local Ollama, the seven attribute questions for every
// Platform Library exercise, and writes the labels `build.mjs` ranks on.
//
//   node tools/exercise-substitutes/label.mjs --ollama <base URL, for example
//     http://localhost:11434> [--model clef] [--descriptions] [--out <path>]
//
// Needs WGER_REPO: a wger checkout at the commit the seed records in
// metadata.source_commit, for each exercise's wger text.
//
// Exit status: 0 done, 1 incomplete (an exercise failed, or the run stopped
// early), 64 usage, 65 a data file that does not parse or a wger checkout at
// the wrong commit, 66 a missing input, 69 the model or the endpoint
// unavailable.
//
// A port of apps/mobile/tool/open_food_facts_bundle/label_aisles.dart: the
// same model discovery, request shape, one request at a time, retry and
// timeout constants, consecutive-failure stop, checkpoints and
// write-once-at-end. It stores Clef's full probabilities. It runs only on a
// maintainer's machine (about 90 minutes of GPU time over the whole library),
// never in CI. The logic is in lib.mjs. See docs/designs/exercise-substitutes.md,
// "The labels" and item 3.

import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { setTimeout as sleep } from "node:timers/promises";

import {
  buildQuestions,
  keptLabels,
  labelAnswersFromResponse,
  labelState,
  matchOllamaModel,
  parseLabels,
  questionHash,
  reusableLabels,
  seedHashOf,
  serializeLabels,
  shortHash,
  wgerText,
} from "./lib.mjs";

const repoRoot = fileURLToPath(new URL("../../", import.meta.url));
const seedPath = resolve(
  repoRoot,
  "apps/mobile/assets/seeds/platform_exercises.json",
);
const defaultOutPath = resolve(
  repoRoot,
  "tools/data/exercise-substitutes/attribute-labels.ndjson",
);
const translationsRelativePath = "wger/exercises/fixtures/translations.json";

const USAGE = `Usage:
  node tools/exercise-substitutes/label.mjs --ollama <base URL> [--model <name>] [--descriptions] [--out <path>]`;

// The Dart labeller's constants (label_aisles.dart), unchanged.
const DEFAULT_MODEL = "clef";
const REQUEST_TIMEOUT_MS = 300_000;
const ATTEMPTS_PER_EXERCISE = 3;
const RETRY_DELAY_MS = 5_000;
const STOP_AFTER_FAILED_IN_A_ROW = 10;
const CHECKPOINT_EVERY = 500;
const PROGRESS_EVERY = 50;

const EXIT_DONE = 0;
const EXIT_INCOMPLETE = 1;
const EXIT_USAGE = 64;
const EXIT_BAD_DATA = 65;
const EXIT_NO_INPUT = 66;
const EXIT_UNAVAILABLE = 69;

/** A failure that ends the run with an exit status and a message. */
class Exit extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

async function run(args) {
  const options = parseOptions(args, {
    valued: new Set(["--ollama", "--model", "--out"]),
    flags: new Set(["--descriptions"]),
  });
  const ollama = options == null ? null : ollamaBase(options.get("--ollama"));
  const modelOption = options?.get("--model") ?? DEFAULT_MODEL;
  if (options == null || ollama == null || modelOption === "") {
    throw new Exit(EXIT_USAGE, USAGE);
  }
  if (options.has("--descriptions")) {
    // The description stage is a contingency the acceptance check has not
    // called for (spec, "Descriptions, if needed"), so it is not built.
    throw new Exit(
      EXIT_NO_INPUT,
      "--descriptions needs tools/data/exercise-substitutes/descriptions.ndjson, " +
        "which tools/exercise-substitutes/describe.mjs writes, and neither exists " +
        "yet: the description stage is built only if the acceptance check calls " +
        'for it (docs/designs/exercise-substitutes.md, "Descriptions, if needed").',
    );
  }
  const outPath = resolve(options.get("--out") ?? defaultOutPath);
  const checkpointPath = `${outPath}.checkpoint`;

  const seed = parseFile(seedPath, JSON.parse);
  const translations = readWgerTranslations(seed);
  const inputs = exerciseInputs(seed, translations);

  const model = await findModel(ollama, modelOption);
  const header = {
    questionHash: questionHash(),
    model: model.name,
    modelDigest: model.digest,
  };
  return labelEveryExercise({
    ollama,
    header,
    inputs,
    outPath,
    checkpointPath,
  });
}

// ---------------------------------------------------------------------------
// Options.
// ---------------------------------------------------------------------------

/**
 * `--name value` or `--name=value` for `valued`, `--name` for `flags`, as a
 * Map; `null` for anything else or a repeated option.
 */
function parseOptions(args, { valued, flags }) {
  const values = new Map();
  for (let i = 0; i < args.length; i += 1) {
    const [name, ...inline] = args[i].split("=");
    if (values.has(name)) {
      return null;
    }
    if (flags.has(name) && inline.length === 0) {
      values.set(name, true);
      continue;
    }
    if (!valued.has(name)) {
      return null;
    }
    const value =
      inline.length > 0
        ? inline.join("=")
        : i + 1 < args.length && !args[i + 1].startsWith("--")
          ? args[++i]
          : null;
    if (value == null) {
      return null;
    }
    values.set(name, value);
  }
  return values;
}

/** The base URL with no trailing slash, or `null` when it cannot be one. */
function ollamaBase(option) {
  if (option == null) {
    return null;
  }
  let url;
  try {
    url = new URL(option);
  } catch {
    return null;
  }
  if ((url.protocol !== "http:" && url.protocol !== "https:") || !url.host) {
    return null;
  }
  return option.replace(/\/+$/, "");
}

// ---------------------------------------------------------------------------
// Inputs.
// ---------------------------------------------------------------------------

/** A file that does not parse exits 65, naming the path. */
function parseFile(path, parse) {
  if (!existsSync(path)) {
    throw new Exit(EXIT_NO_INPUT, `No file at ${path}.`);
  }
  try {
    return parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Exit(EXIT_BAD_DATA, `${path}: ${error.message}`);
  }
}

/**
 * The wger translations fixture as `Map<pk, entry>`, from `$WGER_REPO` at the
 * commit the seed records. The commit check keeps every label's wger text the
 * text the seed was built from.
 */
function readWgerTranslations(seed) {
  const repo = process.env.WGER_REPO;
  if (!repo) {
    throw new Exit(
      EXIT_NO_INPUT,
      "WGER_REPO is not set: point it at a wger checkout " +
        `(https://github.com/wger-project/wger) at commit ${seed.metadata?.source_commit}.`,
    );
  }
  let head;
  try {
    head = execFileSync("git", ["-C", repo, "rev-parse", "HEAD"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
  } catch (error) {
    throw new Exit(
      EXIT_NO_INPUT,
      `WGER_REPO (${repo}) is not a git checkout: ${String(error.stderr ?? error.message).trim()}`,
    );
  }
  const expected = seed.metadata?.source_commit;
  if (head !== expected) {
    throw new Exit(
      EXIT_BAD_DATA,
      `WGER_REPO (${repo}) is at ${head}, but the seed was built from wger ` +
        `${expected}: check out ${expected} there first.`,
    );
  }
  const fixture = parseFile(resolve(repo, translationsRelativePath), JSON.parse);
  if (!Array.isArray(fixture)) {
    throw new Exit(
      EXIT_BAD_DATA,
      `${resolve(repo, translationsRelativePath)}: is not a JSON array.`,
    );
  }
  return new Map(fixture.map((entry) => [entry?.pk, entry]));
}

/**
 * One `{id, name, state, seedHash, inputHash}` per seed exercise, in id order
 * (code units), which is the order requests are sent in.
 */
function exerciseInputs(seed, translations) {
  const categoryNames = new Map(
    (seed.categories ?? []).map((category) => [category.id, category.name]),
  );
  return [...seed.exercises]
    .sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0))
    .map((exercise) => {
      const categoryName = categoryNames.get(exercise.category_id);
      const state = labelState(
        exercise,
        categoryName,
        wgerText(translations, exercise.source_attribution?.translation_pk),
      );
      return {
        id: exercise.id,
        name: exercise.name,
        state,
        seedHash: seedHashOf(exercise, categoryName),
        inputHash: shortHash(JSON.stringify(state)),
      };
    });
}

/** A labels file, or no labels when there is no file. */
function readLabels(path) {
  return existsSync(path)
    ? parseFile(path, parseLabels)
    : { header: null, labels: new Map() };
}

/** Through a temporary file next to `path` and a rename. */
function writeWhole(path, text) {
  mkdirSync(dirname(path), { recursive: true });
  const temporary = `${path}.tmp`;
  writeFileSync(temporary, text);
  renameSync(temporary, path);
}

// ---------------------------------------------------------------------------
// The model.
// ---------------------------------------------------------------------------

/** `{name, digest}` of the model `--model` names; exits 69 otherwise. */
async function findModel(ollama, option) {
  const url = `${ollama}/api/tags`;
  let match = null;
  try {
    const response = await exchange(url);
    match =
      response.status === 200
        ? matchOllamaModel(JSON.parse(response.body), option)
        : null;
  } catch (error) {
    throw new Exit(
      EXIT_UNAVAILABLE,
      `Could not ask ${url} for the model "${option}": ${failureText(error)}`,
    );
  }
  if (match == null) {
    throw new Exit(EXIT_UNAVAILABLE, `${url} does not list the model "${option}".`);
  }
  return match;
}

/** One request and its whole body, within the timeout. */
async function exchange(url, jsonBody) {
  const response = await fetch(url, {
    method: jsonBody === undefined ? "GET" : "POST",
    headers:
      jsonBody === undefined ? undefined : { "content-type": "application/json" },
    body: jsonBody === undefined ? undefined : JSON.stringify(jsonBody),
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
  });
  return { status: response.status, body: await response.text() };
}

/** Connection refused, a timeout, a dropped connection, or a body not JSON. */
function failureText(error) {
  if (error instanceof SyntaxError) {
    // Its text repeats the whole body.
    return "a body that is not JSON";
  }
  if (error?.name === "TimeoutError") {
    return `no answer within ${REQUEST_TIMEOUT_MS / 1000} s`;
  }
  const cause = error?.cause?.code ?? error?.cause?.message;
  return cause ? `${error.message} (${cause})` : String(error?.message ?? error);
}

// ---------------------------------------------------------------------------
// label.
// ---------------------------------------------------------------------------

/**
 * Every exercise with no reusable label is sent, and the labels file is
 * written once, at the end, under one question and one model.
 */
async function labelEveryExercise({
  ollama,
  header,
  inputs,
  outPath,
  checkpointPath,
}) {
  const committed = readLabels(outPath);
  const checkpoint = readCheckpoint(checkpointPath, header);
  const current = { questionHash: header.questionHash, modelDigest: header.modelDigest };
  const reused = reusableLabels(inputs, [committed, checkpoint], current);
  const fromEarlierRun = reusableLabels(inputs, [checkpoint], current);
  const toSend = inputs.filter((input) => !reused.has(input.id));
  process.stderr.write(
    `${toSend.length} exercises to label; ${reused.size} reused.\n`,
  );

  const asker = new ModelAsker(ollama, header.model);
  const result = await asker.ask(toSend, (made) =>
    writeWhole(
      checkpointPath,
      serializeLabels(header, new Map([...fromEarlierRun, ...made])),
    ),
  );
  if (result == null) {
    throw new Exit(
      EXIT_UNAVAILABLE,
      "The server does not serve /v1/systemone; it needs a newer Ollama.",
    );
  }
  const { made, failed, stoppedEarly } = result;

  // A sent exercise with no new label keeps its old one, when the old one was
  // made under this question and model (see keptLabels).
  const unmade = toSend.filter((input) => !made.has(input.id)).map((input) => input.id);
  const kept = keptLabels(unmade, [committed, checkpoint], current);
  const labels = new Map();
  for (const input of inputs) {
    const label = made.get(input.id) ?? reused.get(input.id) ?? kept.get(input.id);
    if (label !== undefined) {
      labels.set(input.id, label);
    }
  }
  writeWhole(outPath, serializeLabels(header, labels));
  rmSync(checkpointPath, { force: true });

  printSummary({
    outPath,
    header,
    reused: reused.size,
    made: made.size,
    failed,
    kept,
    notSent: toSend.length - made.size - failed.length,
    unlabelled: inputs.filter((input) => !labels.has(input.id)),
    stoppedEarly,
  });
  return failed.length === 0 && !stoppedEarly ? EXIT_DONE : EXIT_INCOMPLETE;
}

/** A checkpoint under another question or model gives no labels and is deleted. */
function readCheckpoint(path, current) {
  const checkpoint = readLabels(path);
  const header = checkpoint.header;
  if (
    header != null &&
    header.questionHash === current.questionHash &&
    header.modelDigest === current.modelDigest
  ) {
    return checkpoint;
  }
  rmSync(path, { force: true });
  return { header: null, labels: new Map() };
}

/** Sends exercises one at a time and applies the Dart labeller's failure rules. */
class ModelAsker {
  constructor(ollama, modelName) {
    this.endpoint = `${ollama}/v1/systemone`;
    this.modelName = modelName;
    this.questions = buildQuestions();
    // Only the very first request of a run can say the endpoint is missing. A
    // 404 after that is one exercise's failure, retried like any other status.
    this.sentARequest = false;
  }

  /**
   * `{made: Map<id, label>, failed: [{input, failure}], stoppedEarly}`, or
   * `null` when the first request returned 404. It stops early after
   * STOP_AFTER_FAILED_IN_A_ROW failures in a row.
   */
  async ask(inputs, onCheckpoint) {
    const made = new Map();
    const failed = [];
    const started = Date.now();
    let failedInARow = 0;
    let stoppedEarly = false;
    for (let i = 0; i < inputs.length; i += 1) {
      const input = inputs[i];
      const answer = await this.labelOf(input);
      if (answer.endpointMissing) {
        return null;
      }
      if (answer.label != null) {
        made.set(input.id, answer.label);
        failedInARow = 0;
      } else {
        failed.push({ input, failure: answer.failure });
        failedInARow += 1;
        process.stderr.write(
          `  ${input.id} ${input.name}: left unlabelled (${answer.failure})\n`,
        );
      }

      const done = i + 1;
      if (done % CHECKPOINT_EVERY === 0) {
        onCheckpoint(made);
      }
      if (done % PROGRESS_EVERY === 0 || done === inputs.length) {
        process.stderr.write(`${progress(done, inputs.length, Date.now() - started)}\n`);
      }
      if (failedInARow >= STOP_AFTER_FAILED_IN_A_ROW && done < inputs.length) {
        process.stderr.write(
          `Stopping: ${STOP_AFTER_FAILED_IN_A_ROW} exercises in a row were left unlabelled.\n`,
        );
        stoppedEarly = true;
        break;
      }
    }
    return { made, failed, stoppedEarly };
  }

  async labelOf(input) {
    const body = {
      model: this.modelName,
      state: input.state,
      questions: this.questions,
    };
    let failure = null;
    for (let attempt = 0; attempt < ATTEMPTS_PER_EXERCISE; attempt += 1) {
      if (attempt > 0) {
        await sleep(RETRY_DELAY_MS);
      }
      const isFirstRequest = !this.sentARequest;
      this.sentARequest = true;
      try {
        const response = await exchange(this.endpoint, body);
        if (response.status === 404 && isFirstRequest) {
          return { endpointMissing: true };
        }
        if (response.status !== 200) {
          failure = `HTTP ${response.status}`;
          continue;
        }
        const answers = labelAnswersFromResponse(JSON.parse(response.body));
        if (answers != null) {
          return {
            label: {
              id: input.id,
              seedHash: input.seedHash,
              inputHash: input.inputHash,
              answers,
            },
          };
        }
        failure = "no usable answer";
      } catch (error) {
        failure = failureText(error);
      }
    }
    return { failure };
  }
}

function progress(done, total, elapsedMs) {
  const secondsEach = elapsedMs / 1000 / done;
  const left = Math.round(secondsEach * (total - done));
  return `  ${done} of ${total} done, ${secondsEach.toFixed(1)} s each, about ${duration(left)} left`;
}

function duration(seconds) {
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.floor(seconds / 60) % 60;
  const rest = seconds % 60;
  return hours > 0
    ? `${hours} h ${minutes} min`
    : minutes > 0
      ? `${minutes} min ${rest} s`
      : `${rest} s`;
}

function printSummary({
  outPath,
  header,
  reused,
  made,
  failed,
  kept,
  notSent,
  unlabelled,
  stoppedEarly,
}) {
  const lines = [
    "Attribute labels",
    `  written to:            ${outPath}`,
    `  model:                 ${header.model} (${header.modelDigest})`,
    `  question hash:         ${header.questionHash}`,
    `  labels reused:         ${reused}`,
    `  labels made:           ${made}`,
    `  exercises failed:      ${failed.length}`,
    `  kept an old label:     ${kept.size}`,
  ];
  if (stoppedEarly) {
    lines.push(`  not sent (stopped early): ${notSent}`);
  }
  lines.push(`  unlabelled exercises:  ${unlabelled.length}`);
  if (failed.length > 0) {
    lines.push("  failed:");
    for (const { input, failure } of failed) {
      lines.push(`    ${input.id} ${input.name}: ${failure}`);
    }
  }
  if (unlabelled.length > 0) {
    lines.push("  unlabelled:");
    for (const input of unlabelled) {
      lines.push(`    ${input.id} ${input.name}`);
    }
  }
  process.stdout.write(`${lines.join("\n")}\n`);
}

// Last, so the classes above are initialized before it runs.
try {
  process.exitCode = await run(process.argv.slice(2));
} catch (error) {
  if (!(error instanceof Exit)) {
    throw error;
  }
  if (error.message) {
    process.stderr.write(`${error.message}\n`);
  }
  process.exitCode = error.status;
}
