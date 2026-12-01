// The pure functions of the Exercise Substitutes pipeline
// (docs/designs/exercise-substitutes.md): the question Clef answers, the
// hashes that decide when a label is out of date, the ranking that turns
// labels into each Platform Library exercise's Substitutes, the build report,
// the shipped file's bytes, and the parsers of the committed data files.
//
// No I/O happens here. `label.mjs` and `build.mjs` read and write files and
// call these functions, and apps/server/test/exercise-substitutes-lib.test.mjs
// unit-tests them, which is what lets CI trust `build.mjs --check` to cover
// every ranking rule.

import { createHash } from "node:crypto";

// ---------------------------------------------------------------------------
// The question (Appendix A of the spec).
// ---------------------------------------------------------------------------

// Copied character for character from the spec's Appendix A. Any change here,
// down to one backtick, changes questionHash() and makes every committed label
// unusable until `label` runs again, so edit the spec and this text together.
export const EVIDENCE_LINE =
  "Read `description` first: it says what the exercise actually does, and it decides the answer when it speaks to the question. `exercise` is the name: rely on it where the description is missing or silent. `seed_category` and `seed_equipment` are unreliable hints. `seed_dimensions` is how the exercise is logged today: a useful hint, though load, reps is sometimes a default. Choose `unknown` only when the evidence does not settle it.";

export const ATTRIBUTE_QUESTIONS = deepFreeze([
  {
    attribute: "pattern",
    instruction:
      "What is the main movement of `exercise`, whatever the apparatus?",
    options: [
      [
        "horizontal_press",
        "Pressing away from the chest on a flat line with the torso flat or upright, including flat bench press, chest press and push-ups.",
      ],
      [
        "incline_press",
        "Pressing away from the chest upward at an incline between flat and overhead.",
      ],
      [
        "decline_press",
        "Pressing away from the chest downward at a decline.",
      ],
      [
        "vertical_press",
        "Pressing a load overhead along the line of the torso.",
      ],
      [
        "fly",
        "Arms sweep toward each other in an arc with nearly fixed elbows, chest-focused.",
      ],
      [
        "dip",
        "The body lowers and rises between supports by bending and straightening the elbows.",
      ],
      [
        "raise",
        "Arms lift forward or out to the side with nearly fixed elbows, shoulder-focused.",
      ],
      [
        "rear_delt_raise",
        "Arms sweep backward in an arc, with the rear of the shoulder doing the work, including reverse flies and face pulls.",
      ],
      [
        "horizontal_pull",
        "Pulling toward the torso on a horizontal line, including all rows.",
      ],
      [
        "vertical_pull",
        "Pulling down from overhead or the body up to a bar, including pulldowns and pull-ups.",
      ],
      [
        "pullover",
        "Straight or nearly straight arms pull from overhead down in front of the body, including straight-arm pulldowns.",
      ],
      [
        "shrug",
        "Shoulders lift toward the ears.",
      ],
      [
        "squat",
        "Hips and knees bend together with both feet level and the torso carrying or holding the load, including goblet and hack squats.",
      ],
      [
        "lunge",
        "One leg leads and takes most of the load, including split squats, step-ups and Bulgarian squats.",
      ],
      [
        "leg_press",
        "Pushing a platform or sled away with the legs while the torso is supported.",
      ],
      [
        "hip_hinge",
        "Hips move back and forward with little knee bend and the load pulled by the hips, including deadlifts, Romanian deadlifts and good mornings.",
      ],
      [
        "hip_thrust",
        "Hips drive upward from a bent position with the shoulders or back supported, including bridges.",
      ],
      [
        "knee_extension",
        "The knee straightens with the thigh still.",
      ],
      [
        "knee_flexion",
        "The knee bends with the thigh still, including all leg curls.",
      ],
      [
        "hip_abduction",
        "The leg moves out to the side, away from the body's midline.",
      ],
      [
        "hip_adduction",
        "The leg moves in toward the body's midline.",
      ],
      [
        "calf_raise",
        "The heel lifts by pointing the foot.",
      ],
      [
        "elbow_flexion",
        "The elbow bends with the upper arm still, including all arm curls.",
      ],
      [
        "elbow_extension",
        "The elbow straightens with the upper arm still, including pushdowns, kickbacks and skull crushers.",
      ],
      [
        "wrist",
        "The wrist bends, extends or rotates, or the grip works on its own.",
      ],
      [
        "trunk_flexion",
        "The spine curls or the legs lift toward the trunk, including crunches, sit-ups and leg raises.",
      ],
      [
        "trunk_rotation",
        "The torso twists or bends sideways.",
      ],
      [
        "anti_movement",
        "The torso holds still against a force, including planks and pallof presses.",
      ],
      [
        "carry",
        "Walking while holding a load.",
      ],
      [
        "olympic",
        "A snatch, clean or jerk, or a direct variation of one.",
      ],
      [
        "plyometric",
        "Jumping, bounding or throwing for explosive power.",
      ],
      [
        "cardio",
        "Sustained conditioning, including running, cycling, rowing and burpees for time.",
      ],
      [
        "stretch",
        "Lengthening or mobilising tissue, including foam rolling.",
      ],
      [
        "other",
        "A resistance movement that fits none of the other patterns.",
      ],
    ],
  },
  {
    attribute: "muscle",
    instruction:
      "Which one muscle does most of the work in `exercise`? A grip, angle or stance that shifts the emphasis decides the answer.",
    options: [
      [
        "pec_sternal",
        "The large lower and middle chest, worked by flat and decline presses, dips and flies.",
      ],
      [
        "pec_clavicular",
        "The upper chest, worked by incline presses and low-to-high flies.",
      ],
      [
        "delt_anterior",
        "The front shoulder, worked by overhead presses and front raises.",
      ],
      [
        "delt_lateral",
        "The side shoulder, worked by lateral raises and upright rows.",
      ],
      [
        "delt_posterior",
        "The rear shoulder, worked by reverse flies and face pulls.",
      ],
      [
        "lats",
        "The broad back muscles that draw the upper arm down and back, worked by pulldowns, pull-ups and many rows.",
      ],
      [
        "upper_traps",
        "The muscle between neck and shoulder, worked by shrugs.",
      ],
      [
        "mid_back",
        "The muscles between the shoulder blades, worked by wide rows and scapular retraction.",
      ],
      [
        "erectors",
        "The muscles along the spine, worked by back extensions.",
      ],
      [
        "biceps",
        "The front of the upper arm, worked by supinated curls.",
      ],
      [
        "brachialis",
        "The deep elbow flexors, worked by hammer and reverse curls.",
      ],
      [
        "triceps",
        "The back of the upper arm, worked by pushdowns, kickbacks and close-grip presses.",
      ],
      [
        "forearm",
        "The forearm and grip.",
      ],
      [
        "rectus_abdominis",
        "The front abdominal wall, worked by crunches and leg raises.",
      ],
      [
        "obliques",
        "The sides of the trunk, worked by rotation and side bends.",
      ],
      [
        "glute_max",
        "The large buttock muscle, worked by hip thrusts, bridges and kickbacks.",
      ],
      [
        "hip_abductors",
        "The outer hip muscles, worked by moving the leg out to the side.",
      ],
      [
        "hip_adductors",
        "The inner thigh, worked by moving the leg toward the midline.",
      ],
      [
        "hip_flexors",
        "The muscles that lift the thigh toward the trunk.",
      ],
      [
        "quads",
        "The front of the thigh, worked by squats, leg presses and leg extensions.",
      ],
      [
        "hamstrings",
        "The back of the thigh, worked by leg curls and Romanian deadlifts.",
      ],
      [
        "gastrocnemius",
        "The main calf muscle, worked by straight-leg calf raises.",
      ],
      [
        "soleus",
        "The deep calf muscle, worked by bent-knee calf raises.",
      ],
      [
        "whole_body",
        "No single muscle leads: cardio, Olympic lifts, whole-body conditioning, or a general stretch.",
      ],
    ],
  },
  {
    attribute: "measurement",
    instruction:
      "How should a set of `exercise` be recorded?",
    options: [
      [
        "external_load_reps",
        "Repetitions against weight that is added and adjustable: free weights, machines, cables, bands, or a weighted vest or belt on a bodyweight movement.",
      ],
      [
        "bodyweight_reps",
        "Repetitions against the person's own body weight with no added or assisting load.",
      ],
      [
        "assisted_load_reps",
        "Repetitions where a machine, band or partner removes part of body weight, so less help means more progress.",
      ],
      [
        "duration",
        "Held or performed for time with no distance recorded: planks, static holds, stretches, timed intervals.",
      ],
      [
        "distance_duration",
        "Covering a distance over time: running, cycling, rowing, swimming, loaded walks.",
      ],
      [
        "completion",
        "Simply done or not done, with nothing to measure.",
      ],
    ],
  },
  {
    attribute: "mechanics",
    instruction:
      "How many joints does `exercise` move under load?",
    options: [
      [
        "compound",
        "Two or more joints move together under load.",
      ],
      [
        "isolation",
        "One joint moves under load.",
      ],
      [
        "na",
        "Not a resistance movement, or nothing moves: stretches, holds, cardio.",
      ],
    ],
  },
  {
    attribute: "purpose",
    instruction:
      "What is `exercise` mainly done for?",
    options: [
      [
        "strength",
        "Building strength or muscle against resistance.",
      ],
      [
        "mobility",
        "Stretching, joint range of motion, warm-up flows and activation drills, even when counted in reps.",
      ],
      [
        "conditioning",
        "Sustained effort for the heart and lungs.",
      ],
      [
        "power",
        "Moving explosively: jumps, throws, Olympic lifts.",
      ],
    ],
  },
  {
    attribute: "laterality",
    instruction:
      "Is each side of the body in `exercise` trained separately?",
    options: [
      [
        "two_sided",
        "Both sides work at the same time, including two dumbbells moving together.",
      ],
      [
        "one_sided",
        "One limb or side works at a time, including alternating, single-arm and single-leg movements.",
      ],
    ],
  },
  {
    attribute: "standing",
    instruction:
      "How standard is `exercise` in ordinary gym training?",
    options: [
      [
        "staple",
        "A standard exercise that most gyms and training programs include, known by this name.",
      ],
      [
        "common",
        "A familiar variation that many lifters know and use.",
      ],
      [
        "niche",
        "An unusual, specialised, branded or rarely programmed variation.",
      ],
    ],
  },
]);

const ATTRIBUTE_IDS = ATTRIBUTE_QUESTIONS.map((question) => question.attribute);

// The option ids each attribute accepts in a label, `unknown` included.
const OPTION_IDS = new Map(
  ATTRIBUTE_QUESTIONS.map((question) => [
    question.attribute,
    new Set([...question.options.map(([id]) => id), "unknown"]),
  ]),
);

/**
 * The `questions` object of one `POST /v1/systemone` request, as
 * `aisleModelRequest` builds it in Dart: each attribute in Appendix A's order,
 * its instruction followed by one space and the evidence line, and its options
 * in Appendix A's order followed by `unknown` mapped to `null`, which is how the
 * endpoint takes an option with no definition.
 */
export function buildQuestions() {
  const questions = {};
  for (const question of ATTRIBUTE_QUESTIONS) {
    const criteria = {};
    for (const [id, definition] of question.options) {
      criteria[id] = definition;
    }
    criteria.unknown = null;
    questions[question.attribute] = {
      type: "choice",
      instructions: `${question.instruction} ${EVIDENCE_LINE}`,
      criteria,
    };
  }
  return questions;
}

/** The hash of everything the question says; see "The labels" in the spec. */
export function questionHash() {
  return shortHash(JSON.stringify(buildQuestions()));
}

// ---------------------------------------------------------------------------
// Constants.
// ---------------------------------------------------------------------------

// The weight of each attribute in similarity(). `standing` is not here: it
// enters the score as the mainstream factor instead.
export const ATTRIBUTE_WEIGHTS = Object.freeze({
  pattern: 3,
  muscle: 3,
  measurement: 2,
  mechanics: 1,
  purpose: 1,
  laterality: 1,
});

const WEIGHT_TOTAL = Object.values(ATTRIBUTE_WEIGHTS).reduce(
  (sum, weight) => sum + weight,
  0,
);

// A candidate is kept when its similarity, rounded to six decimal places, is at
// least this. 0.55 itself is kept. The spec's "The pilot" says where it comes
// from.
export const SIMILARITY_CUTOFF = 0.55;

// Substitutes kept per exercise: enough for the device to skip what a user has
// shadowed or already added and still show five. Agents get all ten.
export const KEEP = 10;

// The Clef build the acceptance check measured. The acceptance check sets it
// (step 7 of PR 1 in the spec) to the labels header's `modelDigest`. Until
// then, and whenever the labels header names another digest, `build.mjs
// --check` fails, so a new model cannot slip into an unrelated pull request.
// Changing it means running the acceptance check again and recording its
// figures in the spec.
export const ACCEPTED_MODEL_DIGEST = null;

// The test exercises the build report measures precision and coverage on: the
// 15 Weights exercises of the pilot, then one each from Calisthenics, Mobility,
// Endurance and Functional. Ids from apps/mobile/assets/seeds/platform_exercises.json.
export const TEST_ANCHOR_IDS = Object.freeze([
  "01910000-0000-7000-8000-000000000101", // Barbell Squat
  "01910000-0000-7000-8000-000000000102", // Bench Press
  "01910000-0000-7000-8000-000000201277", // Incline Dumbbell Press
  "01910000-0000-7000-8000-000000200371", // Leg Press
  "01910000-0000-7000-8000-000000201904", // Pec Deck
  "01910000-0000-7000-8000-000000200369", // Leg Extension
  "01910000-0000-7000-8000-000000000103", // Deadlift
  "01910000-0000-7000-8000-000000201750", // Romanian Deadlift
  "01910000-0000-7000-8000-000000200364", // Leg Curl
  "01910000-0000-7000-8000-000000200294", // Hip Thrust
  "01910000-0000-7000-8000-801051278734", // Abductor Machine
  "01910000-0000-7000-8000-000000201806", // Lat Pulldown
  "01910000-0000-7000-8000-804147853905", // Bent-Over Barbell Row
  "01910000-0000-7000-8000-000000201893", // Overhead Barbell Press
  "01910000-0000-7000-8000-000000201185", // Triceps Pushdown
  "01910000-0000-7000-8000-000000000104", // Pull-Up
  "01910000-0000-7000-8000-000000201867", // Hip Flexor Stretch
  "01910000-0000-7000-8000-000000201093", // Rowing Machine
  "01910000-0000-7000-8000-000000200960", // Kettlebell Swing
]);

// The 15 Weights test exercises, over which coverage is counted.
export const WEIGHTS_TEST_ANCHOR_IDS = Object.freeze(TEST_ANCHOR_IDS.slice(0, 15));

const LABELS_FORMAT = "perennia-exercise-attribute-labels";
const SUBSTITUTES_FORMAT = "perennia-exercise-substitutes";
const RATINGS_HEADER = [
  "anchor_id",
  "anchor_name",
  "candidate_id",
  "candidate_name",
  "rating",
];
const RATING_VALUES = new Set(["direct", "good", "same", "no"]);
const ACCEPTED_RATINGS = new Set(["direct", "good"]);

// The request's `description` is cut to this many code points.
const DESCRIPTION_LIMIT = 1200;

// The build report's precision and coverage look at this many of each test
// exercise's Substitutes, and likely duplicates must sit in each other's
// first this-many.
const FIRST = 5;
const LIKELY_DUPLICATE_SIMILARITY = 0.8;

// ---------------------------------------------------------------------------
// Hashes and the request state.
// ---------------------------------------------------------------------------

/**
 * The first 16 lowercase hex digits of the SHA-256 of the string's UTF-8
 * bytes. Unlike Dart's `_shortHash`, it hashes the string as given and does
 * not JSON-encode it first: callers pass `JSON.stringify(state)`, which writes
 * no spaces, keeps key order and writes non-ASCII characters as themselves.
 */
export function shortHash(string) {
  return createHash("sha256").update(string, "utf8").digest("hex").slice(0, 16);
}

/**
 * The state `label` sends for one exercise, keys in the order of the spec's
 * state table. `description` is cut to 1,200 code points (not UTF-16 units)
 * and the key is left out when there is no description (null, undefined or
 * the empty string).
 */
export function labelState(exercise, categoryName, description) {
  const state = seedState(exercise, categoryName);
  if (description != null && description !== "") {
    state.description = Array.from(description)
      .slice(0, DESCRIPTION_LIMIT)
      .join("");
  }
  return state;
}

/**
 * labelState without `description`: the seed fields only. A label line's
 * `seedHash` is the hash of this, so `build` can tell a stale label without a
 * wger checkout.
 */
export function seedState(exercise, categoryName) {
  return {
    exercise: exercise.name,
    seed_category: categoryName ?? "none",
    seed_equipment: joinedOrNone(exercise.equipment_ids),
    seed_dimensions: joinedOrNone(exercise.dimension_ids),
  };
}

function joinedOrNone(ids) {
  return Array.isArray(ids) && ids.length > 0 ? ids.join(", ") : "none";
}

/** The current seedHash of a seed exercise. */
export function seedHashOf(exercise, categoryName) {
  return shortHash(JSON.stringify(seedState(exercise, categoryName)));
}

// ---------------------------------------------------------------------------
// wger text.
// ---------------------------------------------------------------------------

const NAMED_ENTITIES = new Map(
  Object.entries({
    amp: "&",
    lt: "<",
    gt: ">",
    quot: '"',
    apos: "'",
    nbsp: " ",
    shy: "",
    ndash: "–",
    mdash: "—",
    minus: "−",
    lsquo: "‘",
    rsquo: "’",
    sbquo: "‚",
    ldquo: "“",
    rdquo: "”",
    bdquo: "„",
    laquo: "«",
    raquo: "»",
    hellip: "…",
    bull: "•",
    middot: "·",
    deg: "°",
    times: "×",
    divide: "÷",
    plusmn: "±",
    frac12: "½",
    frac14: "¼",
    frac34: "¾",
    sup2: "²",
    sup3: "³",
    micro: "µ",
    prime: "′",
    Prime: "″",
    larr: "←",
    rarr: "→",
    uarr: "↑",
    darr: "↓",
    harr: "↔",
    copy: "©",
    reg: "®",
    trade: "™",
    aacute: "á",
    agrave: "à",
    acirc: "â",
    auml: "ä",
    eacute: "é",
    egrave: "è",
    ecirc: "ê",
    euml: "ë",
    iacute: "í",
    icirc: "î",
    iuml: "ï",
    oacute: "ó",
    ocirc: "ô",
    ouml: "ö",
    uacute: "ú",
    ucirc: "û",
    uuml: "ü",
    ccedil: "ç",
    ntilde: "ñ",
    szlig: "ß",
    Auml: "Ä",
    Ouml: "Ö",
    Uuml: "Ü",
    Eacute: "É",
  }),
);

/**
 * The wger text of an exercise: the `fields.description` of the wger
 * translation whose `pk` is `translationPk`, with HTML comments and tags
 * removed (each replaced by a space, so `<p>a</p><p>b</p>` reads "a b"), then
 * named, decimal and hex character references decoded in one pass (so
 * `&amp;lt;` becomes `&lt;`, not `<`), then whitespace runs collapsed to one
 * space and trimmed. `null` when the translation is missing or the text ends
 * up empty.
 *
 * `translations` is either the wger fixture as parsed
 * (`$WGER_REPO/wger/exercises/fixtures/translations.json`: an array of
 * `{model, pk, fields}`) or a Map from pk to such an entry, which `label`
 * builds once so 1,400 lookups do not each scan the fixture.
 *
 * Unknown named references are left as written; a numeric reference to no
 * valid code point becomes U+FFFD.
 */
export function wgerText(translations, translationPk) {
  if (translationPk == null) {
    return null;
  }
  const entry =
    translations instanceof Map
      ? translations.get(translationPk)
      : (translations ?? []).find((candidate) => candidate?.pk === translationPk);
  const description = entry?.fields?.description;
  if (typeof description !== "string") {
    return null;
  }
  const text = decodeEntities(
    description.replace(/<!--[\s\S]*?-->|<\/?[A-Za-z][^>]*>/g, " "),
  )
    .replace(/\s+/g, " ")
    .trim();
  return text === "" ? null : text;
}

function decodeEntities(text) {
  return text.replace(
    /&(?:#([0-9]+)|#[xX]([0-9A-Fa-f]+)|([A-Za-z][A-Za-z0-9]*));/g,
    (match, decimal, hex, name) => {
      if (name !== undefined) {
        return NAMED_ENTITIES.get(name) ?? match;
      }
      const codePoint =
        decimal !== undefined ? Number.parseInt(decimal, 10) : Number.parseInt(hex, 16);
      if (
        !Number.isFinite(codePoint) ||
        codePoint === 0 ||
        codePoint > 0x10ffff ||
        (codePoint >= 0xd800 && codePoint <= 0xdfff)
      ) {
        return "�";
      }
      return String.fromCodePoint(codePoint);
    },
  );
}

// ---------------------------------------------------------------------------
// Ollama model discovery and reusable labels (ports of aisle_pipeline.dart).
// ---------------------------------------------------------------------------

/**
 * The model `--model` names in a `GET /api/tags` response: one whose `name`
 * equals `option`, or, when `option` has no `:` tag, equals it followed by
 * `:latest`. `null` when none does. As `matchOllamaModel` in Dart.
 */
export function matchOllamaModel(tags, option) {
  const models = tags?.models;
  if (!Array.isArray(models)) {
    return null;
  }
  const names = new Set([option]);
  if (!option.includes(":")) {
    names.add(`${option}:latest`);
  }
  for (const model of models) {
    if (
      typeof model?.name === "string" &&
      typeof model?.digest === "string" &&
      names.has(model.name)
    ) {
      return { name: model.name, digest: model.digest };
    }
  }
  return null;
}

/**
 * The labels that need no new request: `Map<id, label>`. A source (a parsed
 * labels file or checkpoint) counts only under the current question hash and
 * the running model's digest, and a label only when its `inputHash` is the
 * exercise's current one. Later sources win, which is how a checkpoint label
 * beats a committed one. As `reusableLabels` in Dart.
 *
 * `inputs` is `[{id, inputHash}]`, one per exercise in `seed.exercises`.
 */
export function reusableLabels(inputs, sources, { questionHash, modelDigest }) {
  const reusable = new Map();
  for (const source of sources) {
    const header = source?.header;
    if (
      header == null ||
      header.questionHash !== questionHash ||
      header.modelDigest !== modelDigest
    ) {
      continue;
    }
    for (const input of inputs) {
      const label = source.labels.get(input.id);
      if (label !== undefined && label.inputHash === input.inputHash) {
        reusable.set(input.id, label);
      }
    }
  }
  return reusable;
}

/**
 * The labels an exercise that `label` sent but could not label falls back to:
 * `Map<id, label>` of any label for it in a source written under the current
 * question hash and the running model's digest, whatever its `inputHash`. The
 * spec says a failed exercise keeps its old label; one made under another
 * question or model cannot, because the file is written under one header and
 * would then claim a model that never made it. Later sources win, as in
 * reusableLabels.
 */
export function keptLabels(ids, sources, { questionHash, modelDigest }) {
  const kept = new Map();
  for (const source of sources) {
    const header = source?.header;
    if (
      header == null ||
      header.questionHash !== questionHash ||
      header.modelDigest !== modelDigest
    ) {
      continue;
    }
    for (const id of ids) {
      const label = source.labels.get(id);
      if (label !== undefined) {
        kept.set(id, label);
      }
    }
  }
  return kept;
}

/**
 * The `answers` of one label from a `POST /v1/systemone` response:
 * `answers.<attribute>.probabilities` for all seven attributes, each in
 * Appendix A's attribute order with its options in Appendix A's order and
 * `unknown` last, every probability rounded to three decimal places and the
 * options that round to 0 (below 0.0005) left out. `null` when an attribute is
 * missing or not an object, when an option is not one of Appendix A's or
 * `unknown`, or when a probability is not a number from 0 to 1: `label`
 * counts that as a failed attempt.
 */
export function labelAnswersFromResponse(response) {
  const answers = isPlainObject(response) ? response.answers : null;
  if (!isPlainObject(answers)) {
    return null;
  }
  const result = {};
  for (const question of ATTRIBUTE_QUESTIONS) {
    const attribute = question.attribute;
    const probabilities = isPlainObject(answers[attribute])
      ? answers[attribute].probabilities
      : null;
    if (!isPlainObject(probabilities)) {
      return null;
    }
    const allowed = OPTION_IDS.get(attribute);
    for (const [option, probability] of Object.entries(probabilities)) {
      if (
        !allowed.has(option) ||
        typeof probability !== "number" ||
        !(probability >= 0 && probability <= 1)
      ) {
        return null;
      }
    }
    const kept = {};
    for (const option of allowed) {
      const probability = probabilities[option];
      if (probability === undefined) {
        continue;
      }
      const rounded = Number(probability.toFixed(3));
      if (rounded > 0) {
        kept[option] = rounded;
      }
    }
    result[attribute] = kept;
  }
  return result;
}

/**
 * The text of attribute-labels.ndjson (or its checkpoint): the header
 * `{format, formatVersion: 1, questionHash, model, modelDigest}`, then one
 * line `{id, seedHash, inputHash, answers}` per label sorted by id in
 * code-unit order, each line ending in a newline. `labels` is `Map<id, label>`.
 */
export function serializeLabels({ questionHash, model, modelDigest }, labels) {
  const lines = [
    JSON.stringify({
      format: LABELS_FORMAT,
      formatVersion: 1,
      questionHash,
      model,
      modelDigest,
    }),
  ];
  for (const id of [...labels.keys()].sort(compareCodeUnits)) {
    const label = labels.get(id);
    lines.push(
      JSON.stringify({
        id,
        seedHash: label.seedHash,
        inputHash: label.inputHash,
        answers: label.answers,
      }),
    );
  }
  return `${lines.join("\n")}\n`;
}

// ---------------------------------------------------------------------------
// Ranking.
// ---------------------------------------------------------------------------

/**
 * Σ over the options of one attribute, except `unknown`, of P_a(x)·P_b(x). An
 * option missing from either side counts as 0.
 */
export function overlap(a, b) {
  if (a == null || b == null) {
    return 0;
  }
  let sum = 0;
  for (const [option, probability] of Object.entries(a)) {
    if (option === "unknown") {
      continue;
    }
    const other = b[option];
    if (typeof other === "number") {
      sum += probability * other;
    }
  }
  return sum;
}

/**
 * (3·pattern + 3·muscle + 2·measurement + mechanics + purpose + laterality) / 11,
 * each term an overlap. `a` and `b` are label answers:
 * `{attribute: {option: probability}}`.
 */
export function similarity(a, b) {
  let sum = 0;
  for (const [attribute, weight] of Object.entries(ATTRIBUTE_WEIGHTS)) {
    sum += weight * overlap(a?.[attribute], b?.[attribute]);
  }
  return sum / WEIGHT_TOTAL;
}

/** P(staple) + 0.5·P(common) of `standing`. */
export function mainstream(b) {
  const standing = b?.standing ?? {};
  return (standing.staple ?? 0) + 0.5 * (standing.common ?? 0);
}

/** similarity(a, b) × (0.5 + mainstream(b)). */
export function score(a, b) {
  return similarity(a, b) * (0.5 + mainstream(b));
}

function roundTo6(value) {
  return Math.round(value * 1e6) / 1e6;
}

function compareCodeUnits(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * `Map<from id, final target id>` for the seed's `exercise_redirects`, each
 * chain followed to its end (a cycle stops where it would repeat).
 */
function redirectTargets(redirects) {
  const direct = new Map();
  for (const redirect of redirects ?? []) {
    direct.set(redirect.from_exercise_id, redirect.to_exercise_id);
  }
  const targets = new Map();
  for (const from of direct.keys()) {
    targets.set(from, followRedirects(direct, from));
  }
  return targets;
}

function followRedirects(direct, id) {
  const seen = new Set([id]);
  let current = id;
  while (direct.has(current)) {
    const next = direct.get(current);
    if (seen.has(next)) {
      break;
    }
    seen.add(next);
    current = next;
  }
  return current;
}

function pairKey(a, b) {
  return `${a}\u0000${b}`;
}

/**
 * Every rating resolved through the redirects and checked against
 * `seed.exercises`. Returns `{resolved, ignored}`: `resolved` is
 * `[{anchorId, candidateId, rating, line}]` in file order; `ignored` is
 * `[{rating, reason}]`, where `rating` is the parsed row as written. A rating
 * is ignored when, after redirects, its anchor and candidate name the same
 * exercise, when either id is outside `seed.exercises`, or when an earlier
 * rating already resolved to the same anchor and candidate (the first in file
 * order counts, so a rating and a merged duplicate of it cannot disagree
 * silently).
 */
export function resolveRatings(seedExercises, ratings, redirects) {
  const ids = new Set(seedExercises.map((exercise) => exercise.id));
  const targets = redirectTargets(redirects);
  const resolved = [];
  const ignored = [];
  const firstLine = new Map();
  for (const rating of ratings) {
    const anchorId = targets.get(rating.anchorId) ?? rating.anchorId;
    const candidateId = targets.get(rating.candidateId) ?? rating.candidateId;
    let reason = null;
    if (!ids.has(anchorId)) {
      reason = `anchor ${anchorId} is not in seed.exercises`;
    } else if (!ids.has(candidateId)) {
      reason = `candidate ${candidateId} is not in seed.exercises`;
    } else if (anchorId === candidateId) {
      reason = `anchor and candidate are the same exercise (${anchorId})`;
    } else if (firstLine.has(pairKey(anchorId, candidateId))) {
      reason = `repeats the pair rated on line ${firstLine.get(
        pairKey(anchorId, candidateId),
      )} once redirects are followed`;
    }
    if (reason !== null) {
      ignored.push({ rating, reason });
      continue;
    }
    firstLine.set(pairKey(anchorId, candidateId), rating.line);
    resolved.push({ anchorId, candidateId, rating: rating.rating, line: rating.line });
  }
  return { resolved, ignored };
}

function correctionSets(resolved) {
  const no = new Set();
  const same = new Set();
  for (const { anchorId, candidateId, rating } of resolved) {
    if (rating === "no") {
      no.add(pairKey(anchorId, candidateId));
    } else if (rating === "same") {
      same.add(pairKey(anchorId, candidateId));
      same.add(pairKey(candidateId, anchorId));
    }
  }
  return { no, same };
}

/**
 * Every exercise's Substitutes: `Map<id, id[]>`, the ranking rule of the spec.
 *
 * - `seedExercises`: `seed.exercises` (`{id, name, ...}`).
 * - `labels`: `Map<id, {answers, ...}>` of the usable labels (the caller has
 *   checked the labels file's question hash). Labels for ids outside
 *   `seedExercises` are ignored.
 * - `ratings`: parsed rated rows (`parseRatings(...)`), resolved here through
 *   `redirects`; a self-pair or an id outside `seedExercises` is ignored.
 * - `redirects`: `seed.exercise_redirects`.
 * - `applyCorrections`: when true, a pair rated `no` is dropped (anchor to
 *   candidate only), a pair rated `same` is dropped in either direction, and a
 *   candidate that forms a `same` pair with one already taken is skipped. When
 *   false, ratings are not read at all; only the build report uses that.
 *
 * For each labelled exercise, the other labelled exercises are kept when their
 * similarity rounded to six decimal places is at least SIMILARITY_CUTOFF,
 * sorted by score (highest first), then name, then id, in code-unit order, and
 * the first KEEP taken. Every redirect's from-id gets its target's list. An
 * exercise with no label has no list and is in no list; empty lists are left
 * out.
 */
export function rankSubstitutes(
  seedExercises,
  labels,
  ratings,
  redirects,
  { applyCorrections },
) {
  const { no, same } = applyCorrections
    ? correctionSets(resolveRatings(seedExercises, ratings, redirects).resolved)
    : { no: new Set(), same: new Set() };
  const labelled = seedExercises
    .filter((exercise) => labels.has(exercise.id))
    .map((exercise) => {
      const answers = labels.get(exercise.id).answers;
      return {
        id: exercise.id,
        name: exercise.name,
        answers,
        factor: 0.5 + mainstream(answers),
      };
    });

  const result = new Map();
  for (const anchor of labelled) {
    const candidates = [];
    for (const candidate of labelled) {
      if (candidate.id === anchor.id) {
        continue;
      }
      const key = pairKey(anchor.id, candidate.id);
      if (no.has(key) || same.has(key)) {
        continue;
      }
      const sim = similarity(anchor.answers, candidate.answers);
      if (roundTo6(sim) < SIMILARITY_CUTOFF) {
        continue;
      }
      candidates.push({
        id: candidate.id,
        name: candidate.name,
        score: sim * candidate.factor,
      });
    }
    candidates.sort(
      (x, y) =>
        y.score - x.score ||
        compareCodeUnits(x.name, y.name) ||
        compareCodeUnits(x.id, y.id),
    );
    const taken = [];
    for (const candidate of candidates) {
      if (taken.some((id) => same.has(pairKey(id, candidate.id)))) {
        continue;
      }
      taken.push(candidate.id);
      if (taken.length === KEEP) {
        break;
      }
    }
    if (taken.length > 0) {
      result.set(anchor.id, taken);
    }
  }

  for (const [from, target] of redirectTargets(redirects)) {
    const list = result.get(target);
    if (list !== undefined) {
      result.set(from, [...list]);
    }
  }
  return result;
}

// ---------------------------------------------------------------------------
// The shipped file.
// ---------------------------------------------------------------------------

/**
 * The bytes of platform_exercise_substitutes.json: compact JSON, substitutes
 * keyed in code-unit order, empty lists left out, one trailing newline.
 */
export function serializeSubstitutes(map) {
  const substitutes = {};
  for (const id of [...map.keys()].sort(compareCodeUnits)) {
    const list = map.get(id);
    if (list.length > 0) {
      substitutes[id] = [...list];
    }
  }
  return `${JSON.stringify({
    format: SUBSTITUTES_FORMAT,
    formatVersion: 1,
    substitutes,
  })}\n`;
}

// ---------------------------------------------------------------------------
// The build report.
// ---------------------------------------------------------------------------

/**
 * The text of build/exercise-substitutes/report.txt, as "The build report" in
 * the spec lists it. Deterministic: every list is in seed, Focus or name
 * order, never in Map or Set iteration order of unordered input.
 *
 * - `seed`: the parsed platform_exercises.json (`categories`, `focuses`,
 *   `exercises`, `exercise_redirects`).
 * - `labels`: `Map<id, label>` of the usable labels (empty when the labels
 *   file's question hash is not current).
 * - `ratings`: `parseRatings(...)`.
 * - `header`: the labels file's header, printed when given.
 * - `testAnchorIds`, `weightsTestAnchorIds`: default to the constants; tests
 *   pass small ones.
 */
export function buildReport({
  seed,
  labels,
  ratings,
  header = null,
  testAnchorIds = TEST_ANCHOR_IDS,
  weightsTestAnchorIds = WEIGHTS_TEST_ANCHOR_IDS,
}) {
  const exercises = seed.exercises;
  const redirects = seed.exercise_redirects ?? [];
  const byId = new Map(exercises.map((exercise) => [exercise.id, exercise]));
  const categoryNames = new Map(
    (seed.categories ?? []).map((category) => [category.id, category.name]),
  );
  const nameOf = (id) => byId.get(id)?.name ?? "(not in seed)";
  const describe = (id) => `${nameOf(id)} (${id})`;

  const { resolved, ignored } = resolveRatings(exercises, ratings, redirects);
  const ratingOf = new Map(
    resolved.map((r) => [pairKey(r.anchorId, r.candidateId), r.rating]),
  );
  const ratedEitherWay = (a, b) =>
    ratingOf.has(pairKey(a, b)) || ratingOf.has(pairKey(b, a));
  const corrected = rankSubstitutes(exercises, labels, ratings, redirects, {
    applyCorrections: true,
  });
  const uncorrected = rankSubstitutes(exercises, labels, ratings, redirects, {
    applyCorrections: false,
  });
  const firstFive = (lists, id) => (lists.get(id) ?? []).slice(0, FIRST);

  const out = [];
  out.push("Exercise Substitutes build report", "");

  // Labels.
  out.push("Labels");
  if (header !== null) {
    out.push(`  model: ${header.model} (${header.modelDigest})`);
    out.push(`  question hash: ${header.questionHash}`);
  }
  const labelled = exercises.filter((exercise) => labels.has(exercise.id));
  const stale = labelled.filter(
    (exercise) =>
      labels.get(exercise.id).seedHash !==
      seedHashOf(exercise, categoryNames.get(exercise.category_id)),
  );
  const unlabelled = exercises.filter((exercise) => !labels.has(exercise.id));
  out.push(`  labelled: ${labelled.length} of ${exercises.length}`);
  out.push(`  stale: ${stale.length}`);
  for (const exercise of stale) {
    out.push(`    ${describe(exercise.id)}`);
  }
  out.push(`  unlabelled: ${unlabelled.length}`);
  for (const exercise of unlabelled) {
    out.push(`    ${describe(exercise.id)}`);
  }
  out.push("");

  // Per Focus, from the shipped (corrected) lists.
  out.push("Substitutes per Focus (shipped lists)");
  const focuses = [...(seed.focuses ?? [])].sort(
    (a, b) => (a.sort_order ?? 0) - (b.sort_order ?? 0) || compareCodeUnits(a.id, b.id),
  );
  const focusLine = (name, members) => {
    const none = members.filter((e) => (corrected.get(e.id) ?? []).length === 0);
    const fewer = members.filter((e) => (corrected.get(e.id) ?? []).length < 3);
    return `  ${name}: ${members.length} exercises, ${none.length} with no Substitute, ${fewer.length} with fewer than three`;
  };
  for (const focus of focuses) {
    out.push(
      focusLine(
        focus.name,
        exercises.filter((e) => (e.focus_ids ?? []).includes(focus.id)),
      ),
    );
  }
  const focusIds = new Set(focuses.map((focus) => focus.id));
  const noFocus = exercises.filter(
    (e) => !(e.focus_ids ?? []).some((id) => focusIds.has(id)),
  );
  if (noFocus.length > 0) {
    out.push(focusLine("(no Focus)", noFocus));
  }
  out.push(focusLine("All", exercises));
  out.push("");

  // Precision and coverage, from the uncorrected first fives.
  out.push("Test exercises (first five, without corrections)");
  let shownTotal = 0;
  let ratedTotal = 0;
  let acceptedTotal = 0;
  const acceptedById = new Map();
  for (const anchorId of testAnchorIds) {
    const shown = firstFive(uncorrected, anchorId);
    let rated = 0;
    let accepted = 0;
    for (const candidateId of shown) {
      const rating = ratingOf.get(pairKey(anchorId, candidateId));
      if (rating !== undefined) {
        rated += 1;
        if (ACCEPTED_RATINGS.has(rating)) {
          accepted += 1;
        }
      }
    }
    shownTotal += shown.length;
    ratedTotal += rated;
    acceptedTotal += accepted;
    acceptedById.set(anchorId, accepted);
    out.push(
      `  ${describe(anchorId)}: ${shown.length} shown, ${rated} rated, ${accepted} accepted`,
    );
  }
  const precision =
    ratedTotal === 0 ? "n/a" : (acceptedTotal / ratedTotal).toFixed(3);
  out.push(`  precision: ${precision} (rated ${ratedTotal} of ${shownTotal} shown)`);
  const covered = weightsTestAnchorIds.filter(
    (id) => (acceptedById.get(id) ?? 0) >= 3,
  ).length;
  out.push(
    `  coverage: ${covered} of ${weightsTestAnchorIds.length} Weights test exercises with three or more accepted`,
  );
  const weightsSet = new Set(weightsTestAnchorIds);
  for (const anchorId of testAnchorIds.filter((id) => !weightsSet.has(id))) {
    out.push(`  ${nameOf(anchorId)}: ${acceptedById.get(anchorId) ?? 0} accepted`);
  }
  const sameInFirstFive = [];
  for (const anchorId of testAnchorIds) {
    const shown = firstFive(uncorrected, anchorId);
    for (let i = 0; i < shown.length; i += 1) {
      for (let j = i + 1; j < shown.length; j += 1) {
        if (
          ratingOf.get(pairKey(shown[i], shown[j])) === "same" ||
          ratingOf.get(pairKey(shown[j], shown[i])) === "same"
        ) {
          sameInFirstFive.push(
            `${nameOf(anchorId)}: ${describe(shown[i])} and ${describe(shown[j])}`,
          );
        }
      }
    }
  }
  out.push(
    `  same pairs within a first five: ${sameInFirstFive.length === 0 ? "none" : sameInFirstFive.length}`,
  );
  for (const line of sameInFirstFive) {
    out.push(`    ${line}`);
  }
  out.push("");

  // Merge candidates.
  out.push("Merge candidates");
  const samePairs = new Map();
  for (const r of resolved) {
    if (r.rating !== "same") {
      continue;
    }
    const [a, b] = orderByName(r.anchorId, r.candidateId, nameOf);
    samePairs.set(pairKey(a, b), [a, b]);
  }
  const sortedPairs = (pairs) =>
    [...pairs].sort(
      ([a1, b1], [a2, b2]) =>
        compareCodeUnits(nameOf(a1), nameOf(a2)) ||
        compareCodeUnits(nameOf(b1), nameOf(b2)) ||
        compareCodeUnits(a1, a2) ||
        compareCodeUnits(b1, b2),
    );
  out.push(`  rated same: ${samePairs.size}`);
  for (const [a, b] of sortedPairs(samePairs.values())) {
    out.push(`    ${describe(a)} = ${describe(b)}`);
  }
  const likelyDuplicates = [];
  for (const exercise of exercises) {
    const a = exercise.id;
    for (const b of firstFive(corrected, a)) {
      if (compareCodeUnits(a, b) >= 0 || ratedEitherWay(a, b)) {
        continue;
      }
      if (!firstFive(corrected, b).includes(a)) {
        continue;
      }
      const sim = similarity(labels.get(a).answers, labels.get(b).answers);
      if (roundTo6(sim) >= LIKELY_DUPLICATE_SIMILARITY) {
        likelyDuplicates.push([...orderByName(a, b, nameOf), sim]);
      }
    }
  }
  const sortedDuplicates = sortedPairs(likelyDuplicates);
  out.push(
    `  likely duplicates (unrated, similarity >= 0.80, each in the other's first five): ${sortedDuplicates.length}`,
  );
  for (const [a, b, sim] of sortedDuplicates) {
    out.push(`    ${describe(a)} ~ ${describe(b)}: similarity ${sim.toFixed(3)}`);
  }
  out.push("");

  // Ignored ratings.
  out.push(`Ignored ratings: ${ignored.length}`);
  for (const { rating, reason } of ignored) {
    out.push(
      `  line ${rating.line}: ${rating.anchorId} -> ${rating.candidateId}: ${reason}`,
    );
  }
  out.push("");

  // Unrated pairs, as CSV rows ready to paste.
  const rows = new Map();
  const addRow = (anchorId, candidateId) => {
    if (!ratingOf.has(pairKey(anchorId, candidateId))) {
      rows.set(pairKey(anchorId, candidateId), [anchorId, candidateId]);
    }
  };
  for (const anchorId of testAnchorIds) {
    for (const candidateId of firstFive(uncorrected, anchorId)) {
      addRow(anchorId, candidateId);
    }
    for (const candidateId of firstFive(corrected, anchorId)) {
      addRow(anchorId, candidateId);
    }
  }
  for (const [a, b] of sortedDuplicates) {
    addRow(a, b);
  }
  out.push(`Unrated pairs to rate: ${rows.size}`);
  out.push(RATINGS_HEADER.join(","));
  for (const [anchorId, candidateId] of sortedPairs(rows.values())) {
    out.push(
      [anchorId, nameOf(anchorId), candidateId, nameOf(candidateId), ""]
        .map(csvField)
        .join(","),
    );
  }
  return `${out.join("\n")}\n`;
}

function orderByName(a, b, nameOf) {
  const order =
    compareCodeUnits(nameOf(a), nameOf(b)) || compareCodeUnits(a, b);
  return order <= 0 ? [a, b] : [b, a];
}

function csvField(value) {
  return /[",\r\n]/.test(value) ? `"${value.replace(/"/g, '""')}"` : value;
}

// ---------------------------------------------------------------------------
// Parsers.
// ---------------------------------------------------------------------------

function fail(line, problem) {
  throw new Error(`line ${line}: ${problem}`);
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function checkKeys(line, object, expected, what) {
  const keys = Object.keys(object);
  for (const key of expected) {
    if (!keys.includes(key)) {
      fail(line, `${what} is missing the key "${key}"`);
    }
  }
  for (const key of keys) {
    if (!expected.includes(key)) {
      fail(line, `${what} has the extra key "${key}"`);
    }
  }
}

function checkString(line, value, key) {
  if (typeof value !== "string" || value === "") {
    fail(line, `"${key}" must be a non-empty string`);
  }
}

/**
 * Parses attribute-labels.ndjson (or a checkpoint). Line 1 is the header
 * `{format, formatVersion, questionHash, model, modelDigest}`; every other
 * line is `{id, seedHash, inputHash, answers}`, where `answers` has exactly
 * the seven attributes and each maps options of Appendix A (or `unknown`) to a
 * probability from 0 to 1. Empty lines are skipped. Returns
 * `{header, labels: Map<id, {id, seedHash, inputHash, answers}>}`. Throws an
 * Error naming the 1-based line and the problem. Whether the question hash is
 * current is the caller's check, not a parse error.
 */
export function parseLabels(text) {
  const lines = text.split("\n");
  let header = null;
  const labels = new Map();
  for (let index = 0; index < lines.length; index += 1) {
    const line = index + 1;
    const raw = lines[index].replace(/\r$/, "");
    if (raw.trim() === "") {
      continue;
    }
    let value;
    try {
      value = JSON.parse(raw);
    } catch (error) {
      fail(line, `not valid JSON (${error.message})`);
    }
    if (!isPlainObject(value)) {
      fail(line, "is not a JSON object");
    }
    if (header === null) {
      if (value.format !== LABELS_FORMAT) {
        fail(line, `header format must be "${LABELS_FORMAT}"`);
      }
      if (value.formatVersion !== 1) {
        fail(line, "header formatVersion must be 1");
      }
      checkKeys(
        line,
        value,
        ["format", "formatVersion", "questionHash", "model", "modelDigest"],
        "the header",
      );
      checkString(line, value.questionHash, "questionHash");
      checkString(line, value.model, "model");
      checkString(line, value.modelDigest, "modelDigest");
      header = value;
      continue;
    }
    checkKeys(line, value, ["id", "seedHash", "inputHash", "answers"], "the label");
    checkString(line, value.id, "id");
    checkString(line, value.seedHash, "seedHash");
    checkString(line, value.inputHash, "inputHash");
    if (labels.has(value.id)) {
      fail(line, `repeats the id ${value.id}`);
    }
    if (!isPlainObject(value.answers)) {
      fail(line, '"answers" must be an object');
    }
    for (const attribute of Object.keys(value.answers)) {
      if (!OPTION_IDS.has(attribute)) {
        fail(line, `unknown attribute "${attribute}"`);
      }
    }
    for (const attribute of ATTRIBUTE_IDS) {
      const probabilities = value.answers[attribute];
      if (probabilities === undefined) {
        fail(line, `missing attribute "${attribute}"`);
      }
      if (!isPlainObject(probabilities)) {
        fail(line, `attribute "${attribute}" must be an object`);
      }
      for (const [option, probability] of Object.entries(probabilities)) {
        if (!OPTION_IDS.get(attribute).has(option)) {
          fail(line, `unknown option "${option}" of attribute "${attribute}"`);
        }
        if (
          typeof probability !== "number" ||
          !(probability >= 0 && probability <= 1)
        ) {
          fail(
            line,
            `probability of "${attribute}.${option}" must be from 0 to 1, found ${JSON.stringify(probability)}`,
          );
        }
      }
    }
    labels.set(value.id, value);
  }
  if (header === null) {
    fail(1, "missing the header");
  }
  return { header, labels };
}

/**
 * Parses ratings.csv: RFC 4180 (quoted fields, doubled quotes inside them,
 * LF or CRLF line ends, an optional byte-order mark), header
 * `anchor_id,anchor_name,candidate_id,candidate_name,rating`. Empty lines are
 * skipped. Returns the rated rows in file order as
 * `[{line, anchorId, anchorName, candidateId, candidateName, rating}]`; a row
 * with an empty rating is not yet rated and is left out, though it still
 * counts toward the repeated-pair check. Throws an Error naming the 1-based
 * line (where the record starts) and the problem.
 */
export function parseRatings(text) {
  const records = csvRecords(text.replace(/^﻿/, ""));
  if (records.length === 0) {
    fail(1, "missing the header");
  }
  const [headerRecord, ...rows] = records;
  if (headerRecord.fields.join(",") !== RATINGS_HEADER.join(",") ||
      headerRecord.fields.length !== RATINGS_HEADER.length) {
    fail(headerRecord.line, `header must be ${RATINGS_HEADER.join(",")}`);
  }
  const seen = new Map();
  const ratings = [];
  for (const { line, fields } of rows) {
    if (fields.length !== RATINGS_HEADER.length) {
      fail(line, `expected ${RATINGS_HEADER.length} fields, found ${fields.length}`);
    }
    const [anchorId, anchorName, candidateId, candidateName, rating] = fields;
    if (anchorId === "") {
      fail(line, "anchor_id is empty");
    }
    if (candidateId === "") {
      fail(line, "candidate_id is empty");
    }
    if (rating !== "" && !RATING_VALUES.has(rating)) {
      fail(line, `unknown rating "${rating}"; expected direct, good, same or no`);
    }
    const key = pairKey(anchorId, candidateId);
    if (seen.has(key)) {
      fail(line, `repeats the pair of line ${seen.get(key)}`);
    }
    seen.set(key, line);
    if (rating === "") {
      continue;
    }
    ratings.push({ line, anchorId, anchorName, candidateId, candidateName, rating });
  }
  return ratings;
}

/** `[{line, fields}]`: the records of a CSV text, empty lines left out. */
function csvRecords(text) {
  const records = [];
  let line = 1;
  let index = 0;
  while (index < text.length) {
    const startLine = line;
    const fields = [];
    let field = "";
    let atRecordEnd = false;
    // An empty line: skip it.
    if (text[index] === "\n" || (text[index] === "\r" && text[index + 1] === "\n")) {
      index += text[index] === "\r" ? 2 : 1;
      line += 1;
      continue;
    }
    while (!atRecordEnd) {
      if (text[index] === '"') {
        index += 1;
        for (;;) {
          if (index >= text.length) {
            fail(startLine, "a quoted field is not closed");
          }
          const char = text[index];
          if (char === '"') {
            if (text[index + 1] === '"') {
              field += '"';
              index += 2;
              continue;
            }
            index += 1;
            break;
          }
          if (char === "\n") {
            line += 1;
          }
          field += char;
          index += 1;
        }
        const next = text[index];
        if (
          next !== undefined &&
          next !== "," &&
          next !== "\n" &&
          !(next === "\r" && text[index + 1] === "\n")
        ) {
          fail(line, "unexpected text after a closing quote");
        }
      } else {
        while (
          index < text.length &&
          text[index] !== "," &&
          text[index] !== "\n" &&
          !(text[index] === "\r" && text[index + 1] === "\n")
        ) {
          if (text[index] === '"') {
            fail(line, "a quote inside an unquoted field");
          }
          field += text[index];
          index += 1;
        }
      }
      fields.push(field);
      field = "";
      if (text[index] === ",") {
        index += 1;
        continue;
      }
      if (text[index] === "\r") {
        index += 1;
      }
      if (text[index] === "\n") {
        index += 1;
        line += 1;
      }
      atRecordEnd = true;
    }
    records.push({ line: startLine, fields });
  }
  return records;
}

// ---------------------------------------------------------------------------

function deepFreeze(value) {
  if (value !== null && typeof value === "object") {
    for (const child of Object.values(value)) {
      deepFreeze(child);
    }
    Object.freeze(value);
  }
  return value;
}
