import assert from "node:assert/strict";
import { readdir, readFile } from "node:fs/promises";
import test from "node:test";

import {
  DOSE_VALIDATION_LIMITS,
  MEAL_VALIDATION_LIMITS,
  PLAN_VALIDATION_LIMITS,
  PROTOCOL_PLAN_VALIDATION_LIMITS,
  SETTINGS_VALIDATION_LIMITS,
  USER_PROFILE_VALIDATION_LIMITS,
  localDateAtOffset,
  validateAgentDose,
  validateAgentFoodEntry,
  validateAgentMealTime,
  validateAgentNutritionGoalTargets,
  validateAgentPrescription,
  validateAgentPrescriptionWrite,
  validateAgentProtocolPeriod,
  validateAgentProtocolSkip,
  validateAgentRoutineCadence,
  validateAgentScheduleRule,
  validateAgentSet,
  validateAgentSettings,
  validateAgentTemplateGroup,
  validateLabResult,
  validateUserProfileSection
} from "../src/index.ts";

// One entry per shared validation domain this runner implements. Dispatch is a
// lookup, not a fallthrough: a vector whose domain is missing here fails loudly
// rather than being judged by whichever validator happened to sit last.
const VALIDATORS_BY_DOMAIN = new Map([
  ["set-validation", (vectorCase) => validateAgentSet(vectorCase.input)],
  ["nutrient-validation", (vectorCase) => validateAgentFoodEntry(vectorCase.input)],
  ["dose-validation", (vectorCase) => validateAgentDose(vectorCase.input)],
  [
    "nutrition-goal-validation",
    (vectorCase) => validateAgentNutritionGoalTargets(vectorCase.input)
  ],
  ["plan-validation", (vectorCase) => validatePlanVectorCase(vectorCase)],
  ["settings-validation", (vectorCase) => validateAgentSettings(vectorCase.input)],
  ["protocol-plan-validation", (vectorCase) => validateProtocolPlanVectorCase(vectorCase)],
  ["meal-validation", (vectorCase) => validateMealVectorCase(vectorCase)],
  [
    "user-profile-validation",
    ({ input }) =>
      validateUserProfileSection(input.section, input.values, {
        referenceYear: input.referenceYear
      })
  ],
  [
    "lab-result-validation",
    (vectorCase) => validateLabResult(vectorCase.input, { today: vectorCase.today })
  ]
]);

// Every other domain under packages/golden-vectors, with who checks it. Every
// vector must land in exactly one place, so a domain in neither table is a
// vector no TypeScript code checks — the silent gap this guard exists to close.
const DOMAINS_OWNED_ELSEWHERE = new Set([
  "analytics", // analytics.golden.test.mjs (also claims vectors with no domain)
  "nutrition-analytics", // nutrition-analytics.golden.test.mjs
  "reading-normalization", // metric-reading-normalization.golden.test.mjs
  "workout-capture", // agent-plan-capture.golden.test.mjs
  "plan-divergence", // agent-plan-capture.golden.test.mjs
  "template-materialize", // agent-plan-materialize.golden.test.mjs
  "exercise-memory", // exercise-memory.golden.test.mjs
  "routine-up-next", // agent-plan-reads.test.mjs (needs Postgres)
  "effect-window", // effect-window.golden.test.mjs
  "protocol-plan", // protocol-plan.golden.test.mjs
  "barcode-candidates", // barcode-candidates.golden.test.mjs
  "food-history", // food-history.golden.test.mjs
  "meal-history", // meal-history.golden.test.mjs
  "training-progress", // training-progress.golden.test.mjs
  "progress-measure", // progress-measure.golden.test.mjs
  "metric-trend", // metric-trend.golden.test.mjs
  "compound-purposes", // compound-purposes.golden.test.mjs
  "lab-result-collapse", // lab-results.golden.test.mjs
  "lab-default-range", // Dart only: no server reader
  // Dart only: Body Tracker measurements have no server implementation, so
  // these vectors pin the app against its own spec.
  "measurement-validation",
  "measurement-delta"
]);

test("server validation matches the shared golden vectors", async () => {
  const vectorsUrl = new URL("../../../packages/golden-vectors/vectors/", import.meta.url);
  const filenames = (await readdir(vectorsUrl)).filter(
    (name) => name.endsWith(".json") && !name.endsWith(".schema.json")
  );

  for (const filename of filenames) {
    const vector = JSON.parse(await readFile(new URL(filename, vectorsUrl), "utf8"));
    if (vector.domain === undefined || DOMAINS_OWNED_ELSEWHERE.has(vector.domain)) {
      continue;
    }
    const validate = VALIDATORS_BY_DOMAIN.get(vector.domain);
    assert.ok(
      validate,
      `${filename}: no TypeScript golden runner implements domain ` +
        `"${String(vector.domain)}". Add it to VALIDATORS_BY_DOMAIN, or to ` +
        "DOMAINS_OWNED_ELSEWHERE if another runner checks it."
    );

    // The TS limits and the vector's limits block must agree exactly so the
    // implementation and the spec stay in lockstep.
    if (vector.domain === "dose-validation") {
      assert.deepEqual(vector.limits, DOSE_VALIDATION_LIMITS, `${filename} limits`);
    }
    if (vector.domain === "plan-validation") {
      assert.deepEqual(
        vector.limits,
        PLAN_VALIDATION_LIMITS,
        `${filename} limits`
      );
    }
    if (vector.domain === "protocol-plan-validation") {
      // The schema version this runner reads; it moves together with the
      // vector file's `schemaVersion` and the Dart runner's constant
      // (packages/golden-vectors/vectors/README.md).
      assert.equal(vector.schemaVersion, 1, `${filename} schemaVersion`);
      assert.deepEqual(
        vector.limits,
        PROTOCOL_PLAN_VALIDATION_LIMITS,
        `${filename} limits`
      );
    }
    if (vector.domain === "meal-validation") {
      // The schema version this runner reads; it moves together with the
      // vector file's `schemaVersion` and the Dart runner's constant
      // (packages/golden-vectors/vectors/README.md).
      assert.equal(vector.schemaVersion, 1, `${filename} schemaVersion`);
      assert.deepEqual(vector.limits, MEAL_VALIDATION_LIMITS, `${filename} limits`);
    }
    if (vector.domain === "user-profile-validation") {
      // The schema version this runner reads; it moves together with the
      // vector file's `schemaVersion` and the Dart runner's constant
      // (packages/golden-vectors/vectors/README.md).
      assert.equal(vector.schemaVersion, 1, `${filename} schemaVersion`);
      assert.deepEqual(
        vector.limits,
        USER_PROFILE_VALIDATION_LIMITS,
        `${filename} limits`
      );
    }
    if (vector.domain === "lab-result-validation") {
      // The schema version this runner reads; it moves together with the
      // vector file's `schemaVersion` and the Dart runner's constant
      // (packages/golden-vectors/vectors/README.md).
      assert.equal(vector.schemaVersion, 1, `${filename} schemaVersion`);
    }
    if (vector.domain === "settings-validation") {
      assert.deepEqual(
        vector.limits,
        SETTINGS_VALIDATION_LIMITS,
        `${filename} limits`
      );
    }

    for (const vectorCase of vector.cases) {
      const result = validate(vectorCase);
      const expected = vectorCase.expected;
      const reason = `${filename} ${vectorCase.name}`;

      assert.equal(result.errors.length === 0, expected.accepted, reason);
      assert.deepEqual(
        result.warnings.map((warning) => warning.rule),
        expected.warningRules,
        reason
      );
      assert.deepEqual(
        result.errors.map((error) => error.rule),
        expected.errorRules,
        reason
      );
    }
  }
});

test("User Profile messages carry the same values as the Dart module", () => {
  const options = { referenceYear: 2026 };
  assert.equal(
    validateUserProfileSection("about_you", { birth_year: 1915 }, options).warnings[0].message,
    "That makes you 111. Check the birth year."
  );
  assert.equal(
    validateUserProfileSection("about_you", { height: { value: 110, unit: "cm" } }, options)
      .warnings[0].message,
    "A height of 110 cm is unusual. Check it."
  );
  assert.equal(
    validateUserProfileSection("about_you", { height: { value: 47.2, unit: "in" } }, options)
      .warnings[0].message,
    "A height of 47.2 in is unusual. Check it."
  );
  assert.equal(
    validateUserProfileSection(
      "health_limitations",
      { text: "h".repeat(1001), none: false },
      options
    ).errors[0].message,
    "Keep this under 1000 characters."
  );
  assert.equal(
    validateUserProfileSection("general_notes", { text: "n".repeat(2001) }, options).errors[0]
      .message,
    "Keep this under 2000 characters."
  );
});

test("Lab Result messages carry the same text as the Dart module", () => {
  const reading = {
    labTestKey: "sodium",
    entered: "140",
    enteredUnit: "mmol/L",
    lab: { collected: "2026-03-04T08:15" },
    timeAnchor: { localDateTime: "2026-03-04T08:15:00", timezoneOffsetMinutes: 600 }
  };
  const options = { today: "2026-03-05" };
  assert.deepEqual(
    validateLabResult({ ...reading, entered: "1000.1" }, options).errors.map(
      ({ rule, field, message }) => ({ rule, field, message })
    ),
    [
      {
        rule: "lab_value_out_of_bounds",
        field: "entered",
        message: "Value must be between 0 and 1000 mmol/L."
      }
    ]
  );
  assert.equal(
    validateLabResult({ ...reading, enteredUnit: "mg/dL" }, options).errors[0].message,
    "Unit not accepted. Use mmol/L, mmol/l."
  );
  assert.equal(
    validateLabResult(
      { ...reading, labTestKey: "wcc", entered: "6.2", enteredUnit: "cells" },
      options
    ).errors[0].message,
    "Unit not accepted. Use x10^9/L, x10^9/l, 10^9/L, 10^9/l."
  );
  assert.equal(
    validateLabResult(
      { ...reading, labTestKey: "haematocrit", entered: "1.5", enteredUnit: "L/L" },
      options
    ).errors[0].message,
    "Value must be between 0 and 1 L/L."
  );
  assert.equal(
    validateLabResult({ ...reading, lab: { ...reading.lab, labName: "n".repeat(81) } }, options)
      .errors[0].message,
    "lab.labName is too long."
  );
  assert.throws(
    () => validateLabResult({ ...reading, labTestKey: "not_a_lab_test" }, options),
    /Unknown Lab Test/
  );
});

test("plan validation rejects non-finite rest", () => {
  const result = validateAgentPrescription({
    mode: "copyPrevious",
    dimensions: ["duration"],
    loadMode: "added",
    repeat: 1,
    restAfterSeconds: Number.POSITIVE_INFINITY,
    values: {}
  });
  assert.deepEqual(
    result.errors.map((issue) => issue.rule),
    ["prescription_rest_after_finite"]
  );
});

test("Prescription write rule rejects a non-null load in either mode", () => {
  for (const mode of ["fixed", "copyPrevious"]) {
    const result = validateAgentPrescriptionWrite({
      mode,
      dimensions: ["load", "reps"],
      loadMode: "added",
      repeat: 3,
      restAfterSeconds: 90,
      values: {
        load: { entered: "60", unit: "kilogram" },
        reps: { entered: "10", unit: "repetition" }
      }
    });
    assert.deepEqual(result.errors, [
      {
        field: "values.load",
        dimension: null,
        rule: "prescription_load_forbidden",
        message: "Workout Templates hold no load.",
        limit: "null"
      }
    ], mode);
  }
  const nullLoad = validateAgentPrescriptionWrite({
    mode: "fixed",
    dimensions: ["load", "reps"],
    loadMode: "added",
    repeat: 3,
    restAfterSeconds: 90,
    values: { load: null, reps: { entered: "10", unit: "repetition" } }
  });
  assert.deepEqual(nullLoad.errors, []);
});

test("Template Group validation rejects fractional and non-finite rounds", () => {
  for (const [rounds, expectedRule] of [
    [1.5, "template_group_rounds_integer"],
    [Number.POSITIVE_INFINITY, "template_group_rounds_finite"],
    [Number.NaN, "template_group_rounds_finite"]
  ]) {
    const result = validateAgentTemplateGroup({
      name: "Circuit",
      colorHex: "#2F6FED",
      rounds,
      memberIds: ["template-exercise-1", "template-exercise-2"]
    });
    assert.deepEqual(
      result.errors.map((issue) => issue.rule),
      [expectedRule],
      `rounds=${String(rounds)}`
    );
    assert.deepEqual(result.warnings, []);
  }
});

test("Routine Cadence validation rejects non-finite window and slots", () => {
  const window = validateAgentRoutineCadence({
    cadenceKind: "rotating",
    cadenceWindow: Number.POSITIVE_INFINITY,
    slots: [1]
  });
  assert.ok(
    window.errors.some((validationIssue) =>
      validationIssue.rule === "cadence_window_finite")
  );

  const slot = validateAgentRoutineCadence({
    cadenceKind: "weekly",
    cadenceWindow: null,
    slots: [Number.NaN]
  });
  assert.ok(
    slot.errors.some((validationIssue) =>
      validationIssue.rule === "routine_entry_slot_finite")
  );
});

function validatePlanVectorCase(vectorCase) {
  // A `"check": "write"` case judges a request; any other case (no `check`,
  // or `"stored"`) judges a stored row.
  if (vectorCase.validator === "prescription") {
    return vectorCase.check === "write"
      ? validateAgentPrescriptionWrite(vectorCase.input)
      : validateAgentPrescription(vectorCase.input);
  }
  if (vectorCase.validator === "templateGroup") {
    return validateAgentTemplateGroup(vectorCase.input);
  }
  if (vectorCase.validator === "routineCadence") {
    return validateAgentRoutineCadence(vectorCase.input);
  }
  throw new Error(`Unknown plan validator: ${String(vectorCase.validator)}.`);
}

// Rules and periods reach the validators as stored JSON, as they reach the
// Dart twin, so a value the codecs would reject (a time of "9:00", a count of
// 2.5) is still judged and reported under its check id.
function validateProtocolPlanVectorCase(vectorCase) {
  const { input } = vectorCase;
  if (vectorCase.validator === "schedule_rule") {
    return validateAgentScheduleRule(input.rule, {
      amountValue: input.amountValue,
      amountEntered: input.amountEntered,
      unit: input.unit,
      route: input.route
    });
  }
  if (vectorCase.validator === "protocol_period") {
    return validateAgentProtocolPeriod({
      startLocalDate: input.startLocalDate,
      endLocalDate: input.endLocalDate,
      period: input.period
    });
  }
  if (vectorCase.validator === "protocol_skip") {
    return validateAgentProtocolSkip({
      localDate: input.localDate,
      plannedLocalTime: input.plannedLocalTime,
      today: input.today
    });
  }
  throw new Error(`Unknown protocol plan validator: ${String(vectorCase.validator)}.`);
}

// Runs the Meal-time rules, and also pins the local-date rule the same vector
// carries: a Meal's localDate is the date of startedAt at its frozen offset
// (docs/designs/meal-logging.md §1), in both directions across midnight.
function validateMealVectorCase(vectorCase) {
  const { input, expected } = vectorCase;
  assert.equal(
    localDateAtOffset(new Date(input.startedAt), input.timezoneOffsetMinutes),
    expected.localDate,
    `m39-meal-validation.json ${vectorCase.name} localDate`
  );
  return validateAgentMealTime(input, { now: new Date(input.now) });
}
