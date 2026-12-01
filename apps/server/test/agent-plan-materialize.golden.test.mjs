import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

import {
  TEMPLATE_MATERIALIZE_GOLDEN_SCHEMA_VERSION,
  materializeAgentTemplateContent,
} from "../src/agent-plan-materialize.ts";

// Moves with the vector file's `schemaVersion`, its schema's constant and the
// app runner's (apps/mobile/test/domain/template_materialize_golden_test.dart):
// an incompatible case-shape change bumps all of them together.
const TEMPLATE_MATERIALIZE_SCHEMA_VERSION = 2;

// The pure m34-plan-materialize runner, kept apart from
// agent-plan-materialize.test.mjs (whose database tests need Postgres) so the
// golden_vectors job checks agent/app materialize parity on every change.
test("TypeScript materialize semantics match every shared M34 app fixture", async () => {
  const vector = JSON.parse(
    await readFile(
      new URL(
        "../../../packages/golden-vectors/vectors/m34-plan-materialize.json",
        import.meta.url,
      ),
      "utf8",
    ),
  );

  assert.equal(vector.name, "m34-plan-materialize");
  assert.equal(vector.domain, "template-materialize");
  assert.equal(vector.schemaVersion, TEMPLATE_MATERIALIZE_SCHEMA_VERSION);
  assert.equal(
    TEMPLATE_MATERIALIZE_GOLDEN_SCHEMA_VERSION,
    TEMPLATE_MATERIALIZE_SCHEMA_VERSION,
  );
  assert.equal(vector.schema, "m34-plan-materialize.schema.json");
  assert.ok(vector.cases.length > 0);

  for (const vectorCase of vector.cases) {
    assert.deepEqual(
      materializeAgentTemplateContent(vectorCase.input),
      vectorCase.expected,
      vectorCase.name,
    );
  }
});
