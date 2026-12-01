import assert from "node:assert/strict";
import test from "node:test";

import {
  ATTRIBUTE_QUESTIONS,
  ATTRIBUTE_WEIGHTS,
  EVIDENCE_LINE,
  KEEP,
  SIMILARITY_CUTOFF,
  TEST_ANCHOR_IDS,
  WEIGHTS_TEST_ANCHOR_IDS,
  buildQuestions,
  buildReport,
  labelState,
  mainstream,
  matchOllamaModel,
  overlap,
  parseLabels,
  parseRatings,
  questionHash,
  rankSubstitutes,
  resolveRatings,
  reusableLabels,
  score,
  seedHashOf,
  seedState,
  serializeSubstitutes,
  shortHash,
  similarity,
  wgerText,
} from "../../../tools/exercise-substitutes/lib.mjs";

// ---------------------------------------------------------------------------
// Fixtures.
// ---------------------------------------------------------------------------

// Answers that are certain on every attribute. Two exercises with these
// answers have similarity 1.
function answers(overrides = {}) {
  return {
    pattern: { squat: 1 },
    muscle: { quads: 1 },
    measurement: { external_load_reps: 1 },
    mechanics: { compound: 1 },
    purpose: { strength: 1 },
    laterality: { two_sided: 1 },
    standing: { staple: 1 },
    ...overrides,
  };
}

function exercise(id, name, extra = {}) {
  return {
    id,
    name,
    category_id: "cat-legs",
    equipment_ids: ["barbell"],
    dimension_ids: ["load", "reps"],
    focus_ids: ["focus-weights"],
    ...extra,
  };
}

// Labels keyed by id, each line with the current seedHash.
function labelsFor(exercises, answersById, categoryName = "Legs") {
  const labels = new Map();
  for (const e of exercises) {
    if (answersById[e.id] === undefined) {
      continue;
    }
    labels.set(e.id, {
      id: e.id,
      seedHash: seedHashOf(e, categoryName),
      inputHash: "0000000000000000",
      answers: answersById[e.id],
    });
  }
  return labels;
}

function rating(anchorId, candidateId, value, line = 2) {
  return {
    line,
    anchorId,
    anchorName: anchorId,
    candidateId,
    candidateName: candidateId,
    rating: value,
  };
}

function rank(exercises, labels, ratings = [], redirects = [], applyCorrections = true) {
  return rankSubstitutes(exercises, labels, ratings, redirects, { applyCorrections });
}

const LABELS_HEADER = JSON.stringify({
  format: "perennia-exercise-attribute-labels",
  formatVersion: 1,
  questionHash: "cf21c3ecb1a8a177",
  model: "clef:latest",
  modelDigest: "sha256:abc",
});

function labelLine(id, overrides = {}) {
  return JSON.stringify({
    id,
    seedHash: "1111111111111111",
    inputHash: "2222222222222222",
    answers: answers(),
    ...overrides,
  });
}

const RATINGS_HEADER = "anchor_id,anchor_name,candidate_id,candidate_name,rating";

// ---------------------------------------------------------------------------
// The question.
// ---------------------------------------------------------------------------

test("buildQuestions lists the seven attributes with Appendix A's option counts, each ending in unknown", () => {
  const questions = buildQuestions();
  assert.deepEqual(Object.keys(questions), [
    "pattern",
    "muscle",
    "measurement",
    "mechanics",
    "purpose",
    "laterality",
    "standing",
  ]);
  const counts = { pattern: 34, muscle: 24, measurement: 6, mechanics: 3, purpose: 4, laterality: 2, standing: 3 };
  for (const [attribute, count] of Object.entries(counts)) {
    const question = questions[attribute];
    assert.equal(question.type, "choice");
    const options = Object.keys(question.criteria);
    assert.equal(options.length, count + 1, attribute);
    assert.equal(options.at(-1), "unknown");
    assert.equal(question.criteria.unknown, null);
    assert.ok(question.instructions.endsWith(` ${EVIDENCE_LINE}`), attribute);
  }
  assert.equal(
    questions.mechanics.instructions,
    `How many joints does \`exercise\` move under load? ${EVIDENCE_LINE}`,
  );
  assert.equal(ATTRIBUTE_QUESTIONS.length, 7);
  assert.equal(questionHash(), shortHash(JSON.stringify(questions)));
  assert.match(questionHash(), /^[0-9a-f]{16}$/);
});

test("constants match the spec", () => {
  assert.deepEqual(ATTRIBUTE_WEIGHTS, {
    pattern: 3,
    muscle: 3,
    measurement: 2,
    mechanics: 1,
    purpose: 1,
    laterality: 1,
  });
  assert.equal(SIMILARITY_CUTOFF, 0.55);
  assert.equal(KEEP, 10);
  assert.equal(TEST_ANCHOR_IDS.length, 19);
  assert.equal(new Set(TEST_ANCHOR_IDS).size, 19);
  assert.deepEqual(WEIGHTS_TEST_ANCHOR_IDS, TEST_ANCHOR_IDS.slice(0, 15));
});

// ---------------------------------------------------------------------------
// Hashes and the state.
// ---------------------------------------------------------------------------

test("shortHash hashes the string as given", () => {
  assert.equal(shortHash(""), "e3b0c44298fc1c14");
  const state = labelState(
    {
      id: "e1",
      name: "Goblet Squat",
      category_id: "c",
      equipment_ids: ["kettlebell", "dumbbell"],
      dimension_ids: ["load", "reps"],
    },
    "Legs",
    "Hold the bell at the chest — squat.",
  );
  assert.equal(
    JSON.stringify(state),
    '{"exercise":"Goblet Squat","seed_category":"Legs","seed_equipment":"kettlebell, dumbbell","seed_dimensions":"load, reps","description":"Hold the bell at the chest — squat."}',
  );
  assert.equal(shortHash(JSON.stringify(state)), "007e61237bdcaf41");
});

test("labelState fills none, cuts the description by code points and leaves out a missing one", () => {
  const bare = { id: "e", name: "Plank", equipment_ids: [], dimension_ids: [] };
  assert.deepEqual(labelState(bare, null, null), {
    exercise: "Plank",
    seed_category: "none",
    seed_equipment: "none",
    seed_dimensions: "none",
  });
  assert.deepEqual(seedState(bare, undefined), labelState(bare, undefined, ""));
  const long = "\u{1F4AA}".repeat(1300);
  const cut = labelState(bare, "Core", long).description;
  assert.equal(Array.from(cut).length, 1200);
  assert.equal(cut.length, 2400);
});

// ---------------------------------------------------------------------------
// wger text.
// ---------------------------------------------------------------------------

test("wgerText strips tags, decodes entities once and collapses whitespace", () => {
  const fixture = [
    { model: "exercises.translation", pk: 7, fields: { description: "other" } },
    {
      model: "exercises.translation",
      pk: 8,
      fields: {
        description:
          "<p>Lie on the bench &amp; press.</p>\n<ul><li>Keep&nbsp;elbows&#44; in</li><li>&#x27;tucked&#X27; &lt;b&gt; &amp;lt; &unknownentity; 5 < 10</li></ul><!-- note -->",
      },
    },
    { model: "exercises.translation", pk: 9, fields: { description: " <p> </p>\n " } },
    { model: "exercises.translation", pk: 10, fields: { description: "" } },
  ];
  const expected =
    "Lie on the bench & press. Keep elbows, in 'tucked' <b> &lt; &unknownentity; 5 < 10";
  assert.equal(wgerText(fixture, 8), expected);
  assert.equal(wgerText(new Map(fixture.map((entry) => [entry.pk, entry])), 8), expected);
  assert.equal(wgerText(fixture, 9), null);
  assert.equal(wgerText(fixture, 10), null);
  assert.equal(wgerText(fixture, 11), null);
  assert.equal(wgerText(fixture, null), null);
});

// ---------------------------------------------------------------------------
// Scoring.
// ---------------------------------------------------------------------------

test("overlap sums the products, leaves out unknown and counts a missing option as 0", () => {
  const a = { squat: 0.6, lunge: 0.2, hip_hinge: 0.1, unknown: 0.1 };
  const b = { squat: 0.5, lunge: 0.2, unknown: 0.3 };
  assert.ok(Math.abs(overlap(a, b) - (0.3 + 0.04)) < 1e-12);
  assert.equal(overlap({ unknown: 1 }, { unknown: 1 }), 0);
  assert.equal(overlap(undefined, b), 0);
});

test("similarity weights the six attributes over 11, mainstream and score use standing", () => {
  const a = answers();
  const b = answers({
    pattern: { squat: 0.5, lunge: 0.5 },
    muscle: { quads: 0.25, glute_max: 0.75 },
    measurement: { external_load_reps: 1 },
    mechanics: { isolation: 1 },
    purpose: { strength: 0.5, unknown: 0.5 },
    laterality: { two_sided: 1 },
    standing: { staple: 0.6, common: 0.3, niche: 0.1 },
  });
  const expected = (3 * 0.5 + 3 * 0.25 + 2 * 1 + 0 + 0.5 + 1) / 11;
  assert.ok(Math.abs(similarity(a, b) - expected) < 1e-12);
  assert.ok(Math.abs(similarity(b, a) - expected) < 1e-12);
  assert.ok(Math.abs(mainstream(b) - 0.75) < 1e-12);
  assert.ok(Math.abs(score(a, b) - expected * 1.25) < 1e-12);
  assert.equal(mainstream({}), 0);
});

// ---------------------------------------------------------------------------
// Ranking.
// ---------------------------------------------------------------------------

test("the cutoff keeps 0.55 after rounding to six places and drops just below", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const atCutoff = answers({
    pattern: { squat: 0.35, lunge: 0.65 },
    muscle: { glute_max: 1 },
  });
  const below = answers({
    pattern: { squat: 0.349, lunge: 0.651 },
    muscle: { glute_max: 1 },
  });
  // Floating point lands just under 0.55; the rounding is what keeps it.
  assert.ok(similarity(answers(), atCutoff) < 0.55);
  const labels = labelsFor(exercises, { a: answers(), b: atCutoff, c: below });
  const lists = rank(exercises, labels);
  assert.deepEqual(lists.get("a"), ["b"]);
});

test("ties break by name, then id, in code-unit order", () => {
  const exercises = [
    exercise("a", "Anchor"),
    exercise("id-2", "apple"),
    exercise("id-3", "Banana"),
    exercise("id-9", "Banana"),
    exercise("id-1", "Banana"),
  ];
  const same = answers();
  const labels = labelsFor(exercises, Object.fromEntries(exercises.map((e) => [e.id, same])));
  // Code units put "B" (66) before "a" (97); localeCompare would not.
  assert.deepEqual(rank(exercises, labels).get("a"), ["id-1", "id-3", "id-9", "id-2"]);
});

test("a higher score wins over name order", () => {
  const exercises = [exercise("a", "Anchor"), exercise("b", "Zed"), exercise("c", "Able")];
  const labels = labelsFor(exercises, {
    a: answers(),
    b: answers(),
    c: answers({ standing: { niche: 1 } }),
  });
  assert.deepEqual(rank(exercises, labels).get("a"), ["b", "c"]);
});

test("each list keeps at most ten", () => {
  const exercises = Array.from({ length: 12 }, (_, i) =>
    exercise(`e${String(i).padStart(2, "0")}`, `Exercise ${String(i).padStart(2, "0")}`),
  );
  const labels = labelsFor(exercises, Object.fromEntries(exercises.map((e) => [e.id, answers()])));
  const lists = rank(exercises, labels);
  assert.equal(lists.size, 12);
  for (const list of lists.values()) {
    assert.equal(list.length, 10);
  }
  assert.deepEqual(lists.get("e00"), exercises.slice(1, 11).map((e) => e.id));
});

test("a no rating removes the pair in its direction only", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const labels = labelsFor(exercises, { a: answers(), b: answers(), c: answers() });
  const lists = rank(exercises, labels, [rating("a", "b", "no")]);
  assert.deepEqual(lists.get("a"), ["c"]);
  assert.deepEqual(lists.get("b"), ["a", "c"]);
  assert.deepEqual(rank(exercises, labels, [rating("a", "b", "no")], [], false).get("a"), ["b", "c"]);
});

test("a same rating removes the pair in both directions", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const labels = labelsFor(exercises, { a: answers(), b: answers(), c: answers() });
  const lists = rank(exercises, labels, [rating("a", "b", "same")]);
  assert.deepEqual(lists.get("a"), ["c"]);
  assert.deepEqual(lists.get("b"), ["c"]);
});

test("a same pair in a third exercise's list keeps only the higher-scored member", () => {
  const exercises = [
    exercise("a", "A"),
    exercise("b", "B"),
    exercise("c", "C"),
    exercise("d", "D"),
  ];
  const labels = labelsFor(exercises, {
    a: answers({ standing: { common: 1 } }),
    b: answers({ standing: { staple: 1 } }),
    c: answers(),
    d: answers({ standing: { niche: 1 } }),
  });
  const ratings = [rating("a", "b", "same")];
  // b is a staple, so it outscores a, and a is skipped; d is not in the pair.
  assert.deepEqual(rank(exercises, labels, ratings).get("c"), ["b", "d"]);
  assert.deepEqual(rank(exercises, labels, ratings, [], false).get("c"), ["b", "a", "d"]);
});

test("a stale label is still ranked, and the report lists it", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B")];
  const labels = labelsFor(exercises, { a: answers(), b: answers() });
  labels.get("b").seedHash = "ffffffffffffffff";
  assert.deepEqual(rank(exercises, labels).get("a"), ["b"]);
  const report = buildReport({
    seed: seedOf(exercises),
    labels,
    ratings: [],
    testAnchorIds: [],
    weightsTestAnchorIds: [],
  });
  assert.match(report, /\n {2}labelled: 2 of 2\n {2}stale: 1\n {4}B \(b\)\n {2}unlabelled: 0\n/);
});

test("an exercise with no label has no list and is in no list", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const labels = labelsFor(exercises, { a: answers(), b: answers() });
  const lists = rank(exercises, labels);
  assert.equal(lists.has("c"), false);
  assert.deepEqual(lists.get("a"), ["b"]);
  assert.deepEqual(lists.get("b"), ["a"]);
  // A label for an id outside the seed is ignored.
  labels.set("x", { id: "x", seedHash: "", inputHash: "", answers: answers() });
  assert.deepEqual(rank(exercises, labels).get("a"), ["b"]);
});

test("a merged id gets its target's list, through a chain", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const labels = labelsFor(exercises, { a: answers(), b: answers(), c: answers() });
  const redirects = [
    { from_exercise_id: "old-a", to_exercise_id: "a" },
    { from_exercise_id: "older-a", to_exercise_id: "old-a" },
    { from_exercise_id: "old-z", to_exercise_id: "z" },
  ];
  const lists = rank(exercises, labels, [], redirects);
  assert.deepEqual(lists.get("old-a"), ["b", "c"]);
  assert.deepEqual(lists.get("older-a"), ["b", "c"]);
  assert.equal(lists.has("old-z"), false);
  // The merged id itself is never a candidate.
  assert.deepEqual(lists.get("b"), ["a", "c"]);
});

test("ratings are resolved through redirects; self-pairs and unknown ids are ignored", () => {
  const exercises = [exercise("a", "A"), exercise("b", "B"), exercise("c", "C")];
  const labels = labelsFor(exercises, { a: answers(), b: answers(), c: answers() });
  const redirects = [{ from_exercise_id: "old-a", to_exercise_id: "a" }];
  const ratings = [
    rating("old-a", "b", "no", 2),
    rating("old-a", "a", "same", 3),
    rating("a", "missing", "no", 4),
    rating("a", "b", "good", 5),
  ];
  const lists = rank(exercises, labels, ratings, redirects);
  assert.deepEqual(lists.get("a"), ["c"]);
  assert.deepEqual(lists.get("b"), ["a", "c"]);

  const { resolved, ignored } = resolveRatings(exercises, ratings, redirects);
  assert.deepEqual(resolved, [{ anchorId: "a", candidateId: "b", rating: "no", line: 2 }]);
  assert.deepEqual(
    ignored.map(({ rating: r, reason }) => [r.line, reason]),
    [
      [3, "anchor and candidate are the same exercise (a)"],
      [4, "candidate missing is not in seed.exercises"],
      [5, "repeats the pair rated on line 2 once redirects are followed"],
    ],
  );

  const report = buildReport({
    seed: seedOf(exercises, redirects),
    labels,
    ratings,
    testAnchorIds: [],
    weightsTestAnchorIds: [],
  });
  assert.match(
    report,
    /Ignored ratings: 3\n {2}line 3: old-a -> a: anchor and candidate are the same exercise \(a\)\n/,
  );
});

// ---------------------------------------------------------------------------
// The report.
// ---------------------------------------------------------------------------

function seedOf(exercises, redirects = []) {
  return {
    categories: [{ id: "cat-legs", name: "Legs" }],
    focuses: [
      { id: "focus-weights", name: "Weights", sort_order: 0 },
      { id: "focus-mobility", name: "Mobility", sort_order: 1 },
    ],
    exercises,
    exercise_redirects: redirects,
  };
}

test("the report's precision counts only rated shown pairs, from the uncorrected first five", () => {
  const exercises = [
    exercise("a", "Anchor"),
    exercise("b", "B"),
    exercise("c", "C"),
    exercise("d", "D"),
    exercise("e", "E"),
    exercise("f", "F"),
    exercise("g", "G", { focus_ids: ["focus-mobility"] }),
  ];
  // Each candidate splits pattern and muscle with an option of its own, so
  // similarity is 0.727 to the anchor and 0.591 between candidates: no pair
  // reaches the likely-duplicate threshold.
  const split = (i) =>
    answers({
      pattern: { squat: 0.5, [["lunge", "leg_press", "hip_hinge", "hip_thrust", "carry", "stretch"][i]]: 0.5 },
      muscle: { quads: 0.5, [["glute_max", "hamstrings", "erectors", "lats", "biceps", "triceps"][i]]: 0.5 },
    });
  const labels = labelsFor(exercises, {
    a: answers(),
    ...Object.fromEntries(exercises.slice(1).map((e, i) => [e.id, split(i)])),
  });
  const ratings = [
    rating("a", "b", "good", 2),
    rating("a", "c", "direct", 3),
    rating("a", "d", "no", 4),
    // g is sixth for a, so not shown: it does not count.
    rating("a", "g", "good", 5),
  ];
  const report = buildReport({
    seed: seedOf(exercises),
    labels,
    ratings,
    testAnchorIds: ["a", "g"],
    weightsTestAnchorIds: ["a"],
  });
  assert.match(report, /\n {2}Anchor \(a\): 5 shown, 3 rated, 2 accepted\n/);
  assert.match(report, /\n {2}G \(g\): 5 shown, 0 rated, 0 accepted\n/);
  assert.match(report, /\n {2}precision: 0\.667 \(rated 3 of 10 shown\)\n/);
  assert.match(report, /\n {2}coverage: 0 of 1 Weights test exercises with three or more accepted\n/);
  assert.match(report, /\n {2}G: 0 accepted\n/);
  assert.match(report, /\n {2}same pairs within a first five: none\n/);
  // Unrated pairs: a's e and f (uncorrected), a's g after d is dropped
  // (corrected), and every pair of g's.
  const csv = report.slice(report.indexOf("anchor_id,anchor_name"));
  assert.equal(
    csv,
    [
      RATINGS_HEADER,
      "a,Anchor,e,E,",
      "a,Anchor,f,F,",
      "g,G,a,Anchor,",
      "g,G,b,B,",
      "g,G,c,C,",
      "g,G,d,D,",
      "g,G,e,E,",
      "",
    ].join("\n"),
  );
  assert.match(report, /\n {2}Weights: 6 exercises, 0 with no Substitute, 0 with fewer than three\n/);
  assert.match(report, /\n {2}Mobility: 1 exercises, 0 with no Substitute, 0 with fewer than three\n/);
});

test("the report shows n/a with nothing rated, per-Focus gaps, same pairs and likely duplicates", () => {
  const exercises = [
    exercise("a", "Anchor"),
    exercise("b", "B"),
    exercise("c", "C"),
    exercise("m", "Mobility Drill", { focus_ids: ["focus-mobility"] }),
  ];
  const labels = labelsFor(exercises, {
    a: answers(),
    b: answers(),
    c: answers(),
    m: answers({
      pattern: { stretch: 1 },
      muscle: { hip_flexors: 1 },
      measurement: { duration: 1 },
      mechanics: { na: 1 },
      purpose: { mobility: 1 },
    }),
  });
  const ratings = [rating("b", "c", "same", 2)];
  const report = buildReport({
    seed: seedOf(exercises),
    labels,
    ratings,
    header: { model: "clef:latest", modelDigest: "sha256:abc", questionHash: "q" },
    testAnchorIds: ["a"],
    weightsTestAnchorIds: ["a"],
  });
  assert.match(report, /\n {2}model: clef:latest \(sha256:abc\)\n/);
  assert.match(report, /\n {2}precision: n\/a \(rated 0 of 2 shown\)\n/);
  assert.match(report, /\n {2}Mobility: 1 exercises, 1 with no Substitute, 1 with fewer than three\n/);
  assert.match(report, /\n {2}Weights: 3 exercises, 0 with no Substitute, 3 with fewer than three\n/);
  assert.match(
    report,
    /\n {2}same pairs within a first five: 1\n {4}Anchor: B \(b\) and C \(c\)\n/,
  );
  assert.match(report, /\n {2}rated same: 1\n {4}B \(b\) = C \(c\)\n/);
  // a and b sit in each other's corrected first five, unrated, similarity 1.
  // c is not in a's corrected list: it forms a same pair with b, taken first.
  assert.match(
    report,
    /likely duplicates \(unrated, similarity >= 0\.80, each in the other's first five\): 1\n {4}Anchor \(a\) ~ B \(b\): similarity 1\.000\n\n/,
  );
  assert.ok(report.endsWith("a,Anchor,b,B,\na,Anchor,c,C,\n"));
  // Deterministic.
  assert.equal(
    report,
    buildReport({
      seed: seedOf(exercises),
      labels,
      ratings,
      header: { model: "clef:latest", modelDigest: "sha256:abc", questionHash: "q" },
      testAnchorIds: ["a"],
      weightsTestAnchorIds: ["a"],
    }),
  );
});

// ---------------------------------------------------------------------------
// The shipped file.
// ---------------------------------------------------------------------------

test("serializeSubstitutes writes compact JSON in code-unit key order with one newline", () => {
  const map = new Map([
    ["b", ["c", "a"]],
    ["B", ["a"]],
    ["a", []],
    ["a2", ["b"]],
  ]);
  assert.equal(
    serializeSubstitutes(map),
    '{"format":"perennia-exercise-substitutes","formatVersion":1,"substitutes":{"B":["a"],"a2":["b"],"b":["c","a"]}}\n',
  );
  assert.equal(
    serializeSubstitutes(new Map()),
    '{"format":"perennia-exercise-substitutes","formatVersion":1,"substitutes":{}}\n',
  );
});

// ---------------------------------------------------------------------------
// Parsers.
// ---------------------------------------------------------------------------

test("parseLabels reads the header and the lines", () => {
  const parsed = parseLabels(`${LABELS_HEADER}\n${labelLine("a")}\n${labelLine("b")}\n`);
  assert.equal(parsed.header.modelDigest, "sha256:abc");
  assert.deepEqual([...parsed.labels.keys()], ["a", "b"]);
  assert.deepEqual(parsed.labels.get("a").answers, answers());
});

test("parseLabels rejects bad files, naming the line", () => {
  const cases = [
    ["", /^line 1: missing the header$/],
    [
      JSON.stringify({ ...JSON.parse(LABELS_HEADER), format: "other" }),
      /^line 1: header format must be "perennia-exercise-attribute-labels"$/,
    ],
    [
      JSON.stringify({ ...JSON.parse(LABELS_HEADER), formatVersion: 2 }),
      /^line 1: header formatVersion must be 1$/,
    ],
    [
      JSON.stringify({ ...JSON.parse(LABELS_HEADER), extra: 1 }),
      /^line 1: the header has the extra key "extra"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a")}\n{"id":"b","seedHash":"x","answers":{}}`,
      /^line 3: the label is missing the key "inputHash"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { note: 1 })}`,
      /^line 2: the label has the extra key "note"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { answers: { ...answers(), apparatus: { barbell: 1 } } })}`,
      /^line 2: unknown attribute "apparatus"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { answers: { ...answers(), standing: undefined } })}`,
      /^line 2: missing attribute "standing"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { answers: answers({ pattern: { squats: 1 } }) })}`,
      /^line 2: unknown option "squats" of attribute "pattern"$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { answers: answers({ muscle: { quads: 1.5 } }) })}`,
      /^line 2: probability of "muscle.quads" must be from 0 to 1, found 1.5$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a", { answers: answers({ muscle: { quads: -0.1 } }) })}`,
      /^line 2: probability of "muscle.quads" must be from 0 to 1, found -0.1$/,
    ],
    [
      `${LABELS_HEADER}\n${labelLine("a")}\n${labelLine("b")}\n${labelLine("a")}`,
      /^line 4: repeats the id a$/,
    ],
    [`${LABELS_HEADER}\n{not json`, /^line 2: not valid JSON/],
  ];
  for (const [text, message] of cases) {
    assert.throws(() => parseLabels(text), { message }, text);
  }
  // unknown is an allowed option.
  assert.doesNotThrow(() =>
    parseLabels(`${LABELS_HEADER}\n${labelLine("a", { answers: answers({ pattern: { unknown: 1 } }) })}`),
  );
});

test("parseRatings reads RFC 4180 CSV and skips unrated rows", () => {
  const text = [
    "﻿" + RATINGS_HEADER,
    'a,"Squat, Barbell",b,"The ""Best"" Press",good',
    "a,A,c,C,",
    "",
    'b,B,c,"Two',
    'Lines",same',
    "c,C,a,A,no",
  ].join("\r\n");
  assert.deepEqual(parseRatings(`${text}\r\n`), [
    {
      line: 2,
      anchorId: "a",
      anchorName: "Squat, Barbell",
      candidateId: "b",
      candidateName: 'The "Best" Press',
      rating: "good",
    },
    {
      line: 5,
      anchorId: "b",
      anchorName: "B",
      candidateId: "c",
      candidateName: "Two\r\nLines",
      rating: "same",
    },
    { line: 7, anchorId: "c", anchorName: "C", candidateId: "a", candidateName: "A", rating: "no" },
  ]);
});

test("parseRatings rejects bad files, naming the line", () => {
  const cases = [
    ["", /^line 1: missing the header$/],
    ["anchor_id,anchor_name,candidate_id,candidate_name", /^line 1: header must be anchor_id,anchor_name,candidate_id,candidate_name,rating$/],
    [`${RATINGS_HEADER}\na,A,b,B,good\na,A,c,C`, /^line 3: expected 5 fields, found 4$/],
    [`${RATINGS_HEADER}\na,A,b,B,good,x`, /^line 2: expected 5 fields, found 6$/],
    [`${RATINGS_HEADER}\na,A,b,B,great`, /^line 2: unknown rating "great"; expected direct, good, same or no$/],
    [`${RATINGS_HEADER}\na,A,b,B,Good`, /^line 2: unknown rating "Good"/],
    [`${RATINGS_HEADER}\na,A,b,B,good\nc,C,a,A,no\na,A,b,B,`, /^line 4: repeats the pair of line 2$/],
    [`${RATINGS_HEADER}\n,A,b,B,good`, /^line 2: anchor_id is empty$/],
    [`${RATINGS_HEADER}\na,"A,b,B,good`, /^line 2: a quoted field is not closed$/],
    [`${RATINGS_HEADER}\na,"A"x,b,B,good`, /^line 2: unexpected text after a closing quote$/],
    [`${RATINGS_HEADER}\na,A"x,b,B,good`, /^line 2: a quote inside an unquoted field$/],
  ];
  for (const [text, message] of cases) {
    assert.throws(() => parseRatings(text), { message }, text);
  }
});

// ---------------------------------------------------------------------------
// Ports used by label.mjs.
// ---------------------------------------------------------------------------

test("matchOllamaModel matches the name or name:latest", () => {
  const tags = {
    models: [
      { name: "other:latest", digest: "d0" },
      { name: "clef:latest", digest: "d1" },
      { name: "clef:q8", digest: "d2" },
    ],
  };
  assert.deepEqual(matchOllamaModel(tags, "clef"), { name: "clef:latest", digest: "d1" });
  assert.deepEqual(matchOllamaModel(tags, "clef:q8"), { name: "clef:q8", digest: "d2" });
  assert.equal(matchOllamaModel(tags, "clef:q4"), null);
  assert.equal(matchOllamaModel({}, "clef"), null);
});

test("reusableLabels needs the current question, the running digest and the input hash; later sources win", () => {
  const header = { questionHash: "q", modelDigest: "d" };
  const committed = {
    header,
    labels: new Map([
      ["a", { id: "a", inputHash: "ha", answers: answers() }],
      ["b", { id: "b", inputHash: "old", answers: answers() }],
    ]),
  };
  const checkpoint = {
    header,
    labels: new Map([["a", { id: "a", inputHash: "ha", answers: answers({ standing: { niche: 1 } }) }]]),
  };
  const otherModel = {
    header: { questionHash: "q", modelDigest: "other" },
    labels: new Map([["c", { id: "c", inputHash: "hc", answers: answers() }]]),
  };
  const reusable = reusableLabels(
    [
      { id: "a", inputHash: "ha" },
      { id: "b", inputHash: "hb" },
      { id: "c", inputHash: "hc" },
    ],
    [committed, otherModel, checkpoint],
    { questionHash: "q", modelDigest: "d" },
  );
  assert.deepEqual([...reusable.keys()], ["a"]);
  assert.deepEqual(reusable.get("a").answers.standing, { niche: 1 });
});
