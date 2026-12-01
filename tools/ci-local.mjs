#!/usr/bin/env node
// Local mirror of .github/workflows/ci.yml — run the CI gate on your machine
// before pushing, so you find failures in seconds rather than after a round
// trip. Hosted CI on the pull request is the authoritative gate; this is the
// contributor convenience that matches it command-for-command.
//
//   pnpm ci:local                # run every job (the full gate)
//   pnpm ci:local mobile js      # run only the named jobs
//   pnpm ci:local --changed      # run only jobs whose paths changed vs `main`
//   pnpm ci:local --list         # list job names and exit
//   pnpm ci:local --skip-db      # skip jobs that need Postgres (js, sync)
//
// Optionally publish the verdict to a PR as a commit status + sticky comment
// (useful when hosted CI is unavailable, e.g. a fork without Actions enabled):
//   pnpm ci:local --changed --publish        # run, then post result to the branch's PR
//   pnpm ci:local --publish --pr 159         # publish to a specific PR number
//   pnpm ci:local --no-run --publish --pr 7  # mark a docs-only PR green w/o running
//   pnpm ci:local --publish --dry-run        # print what would be posted, send nothing
//
// Jobs that need Postgres spin up an ephemeral postgres:16-alpine container
// (named per run, on a free loopback port Docker assigns, removed on exit), so
// several worktrees can run the gate at once. Requires Docker to be running.
//
// This script intentionally runs the SAME commands as ci.yml so a green run
// here means a green run there. When you change ci.yml, update this file too.

import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import process from 'node:process';

const ROOT = new URL('..', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const MOBILE = `${ROOT}/apps/mobile`;

// Run from a git hook (tools/git-hooks/pre-push), we inherit git's repo-local
// environment — GIT_DIR above all. Every child process then sees it, including
// the git calls Flutter makes inside its own SDK folder to work out its version.
// In a linked worktree GIT_DIR is absolute (.git/worktrees/<name>), so Flutter
// reads THIS repo as its framework checkout, reports "0.0.0-unknown", and pub
// fails to solve any SDK-constrained package (fl_chart first). In the main
// checkout it is the relative ".git", which happens to resolve to Flutter's
// own repo — which is why only worktree pushes broke. Drop the variables git
// itself lists as repo-local (the set git's own submodule scripts clear); every
// command here runs with cwd inside the repo, so git still finds it from cwd.
{
  const res = spawnSync('git', ['rev-parse', '--local-env-vars'], { encoding: 'utf8' });
  for (const name of (res.stdout || '').split('\n')) if (name) delete process.env[name];
}

// Each run owns its container and host port. Several worktrees (or agent
// sessions) often run the gate at once on one machine; a fixed name and port
// made one run's `docker rm -f` tear down another run's database mid-test. The
// pid is unique among live runs, and Docker picks a free port (`-p 127.0.0.1::5432`)
// that startPostgres() reads back. The owner label lets a later run sweep
// containers left by a run that was killed before its `finally` could clean up.
const PG_CONTAINER = `prn-ci-local-postgres-${process.pid}`;
const PG_OWNER_LABEL = 'prn-ci-local.owner-pid';
const PG_IMAGE = 'postgres:16-alpine';
const PG_BOOTSTRAP_DB = 'perennia_test';
let pgPort; // host port, assigned by Docker in startPostgres()

// Every DB job gets its OWN database, recreated immediately before it runs.
// ci.yml declares a `services: postgres` block per job, so on hosted CI each job
// starts against a virgin database; sharing one locally let rows from an earlier
// job satisfy — or contradict — a later job's assertions, which is exactly the
// kind of divergence this script exists to rule out.
const dbNameFor = (job) => `${PG_BOOTSTRAP_DB}_${job}`;
// 127.0.0.1, not localhost: the port is published on IPv4 loopback only, and
// localhost can resolve to ::1 first.
const dbUrlFor = (job) =>
  `postgres://postgres:postgres@127.0.0.1:${pgPort}/${dbNameFor(job)}`;

// ---- shell helpers ---------------------------------------------------------

function sleep(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

// Run a command, streaming its output. Returns true on exit code 0.
function run(cmd, { cwd = ROOT, env } = {}) {
  console.log(`\n  $ ${cmd}${cwd !== ROOT ? `   (in ${cwd.replace(ROOT, '.')})` : ''}`);
  const res = spawnSync(cmd, {
    cwd,
    stdio: 'inherit',
    shell: true, // resolves corepack/flutter/dart shims on Windows
    // CI=true matches GitHub Actions: pnpm/test tools run non-interactively
    // (no "remove modules and reinstall?" prompt that would hang the run).
    env: { ...process.env, CI: 'true', ...env },
  });
  return res.status === 0;
}

// Run a command silently and capture stdout (used for probes / git).
function capture(cmd, { cwd = ROOT } = {}) {
  const res = spawnSync(cmd, { cwd, shell: true, encoding: 'utf8' });
  return { ok: res.status === 0, out: (res.stdout || '').trim() };
}

function have(tool) {
  return capture(`${tool} --version`).ok;
}

// ci.yml pins Flutter with FLUTTER_VERSION (its `env:` block) for the jobs
// that set Flutter up (mobile, golden). This script uses whatever Flutter is
// on PATH, so it says when that differs from the pin: another version can
// re-resolve pubspec.lock or break the toolchain where hosted CI does not.
// A warning, not a failure, printed once per run.
let flutterVersionChecked = false;
function checkFlutterVersion() {
  if (flutterVersionChecked) return true;
  flutterVersionChecked = true;
  let pinned;
  try {
    const ciYml = readFileSync(`${ROOT}/.github/workflows/ci.yml`, 'utf8');
    pinned = /^\s*FLUTTER_VERSION:\s*['"]?([^'"\s#]+)/m.exec(ciYml)?.[1];
  } catch {
    return true;
  }
  const probe = capture('flutter --version --machine');
  let local;
  try {
    local = JSON.parse(probe.out.slice(probe.out.indexOf('{'))).frameworkVersion;
  } catch {
    return true;
  }
  if (pinned && local && pinned !== local) {
    console.warn(
      `\n  ⚠ Flutter ${local} is on PATH; ci.yml pins ${pinned} (FLUTTER_VERSION).` +
      `\n    Results can differ from hosted CI. Switch to ${pinned} to match it.`,
    );
  }
  return true;
}

// ---- job definitions -------------------------------------------------------
// Each job mirrors a job in ci.yml. `paths` are the dorny/paths-filter globs
// for --changed. `db` marks jobs needing Postgres. `run` returns a result:
//   true  -> passed
//   false -> failed
//   'skip'-> nothing to do locally (e.g. tool missing)

const JS_PATHS = [
  // The server tests read the Open Food Facts bundle, and check the Nutrient
  // ids, the bundle format and the Food Aisle ids against the three Dart files.
  'apps/server/**', 'apps/mobile/assets/seeds/open_food_facts_bundle.ndjson.gz',
  'apps/mobile/lib/domain/nutrition/nutrition.dart',
  'apps/mobile/lib/domain/nutrition/open_food_facts.dart',
  'apps/mobile/lib/domain/nutrition/food_aisle.dart',
  'tools/generate-wger-platform-exercises.mjs',
  'tools/platform-exercise-cleanup.mjs',
  // The Exercise Substitutes tests read the pipeline, its data and the
  // Platform Library seed.
  'tools/exercise-substitutes/**', 'tools/data/exercise-substitutes/**',
  'apps/mobile/assets/seeds/platform_exercise_substitutes.json',
  'apps/mobile/assets/seeds/platform_exercises.json',
  'packages/lab-catalogue/**', 'tools/generate-lab-test-catalogue.mjs',
  'packages/contract/**', 'packages/golden-vectors/**',
  'sidecars/**', '.node-version', 'package.json', 'pnpm-workspace.yaml',
  'pnpm-lock.yaml', 'tsconfig.base.json', '.github/workflows/ci.yml',
];

const DEPENDENCY_HYGIENE_PATHS = [
  '.github/dependabot.yml', 'tools/check-dependency-hygiene.mjs',
  'package.json', 'pnpm-workspace.yaml', 'pnpm-lock.yaml',
  'apps/server/package.json',
  'packages/contract/package.json', 'packages/golden-vectors/package.json',
  'pubspec.yaml', 'pubspec.lock', 'apps/mobile/pubspec.yaml',
  '.github/workflows/ci.yml',
];

// The ci.yml "Dart golden vectors" step: every Dart test that reads
// packages/golden-vectors, discovered with the same `git grep` rather than
// listed, so a new vector runner cannot be left out. The list is built here
// instead of with `$(...)` so the command also works under cmd.exe.
function runDartGoldenRunners() {
  const found = capture(
    'git grep -l -e golden-vectors -- "test/*_test.dart"', { cwd: MOBILE },
  );
  const runners = found.ok ? found.out.split('\n').filter(Boolean) : [];
  if (!runners.length) {
    console.error('  ✖ No Dart test reads packages/golden-vectors');
    return false;
  }
  console.log(runners.map((f) => `  ${f}`).join('\n'));
  return run(`flutter test ${runners.join(' ')}`, { cwd: MOBILE });
}

const JOBS = {
  dependency_hygiene: {
    title: 'Dependency update coverage',
    paths: DEPENDENCY_HYGIENE_PATHS,
    run: () => run('node tools/check-dependency-hygiene.mjs'),
  },

  release_version: {
    title: 'Release version consistency',
    paths: ['apps/mobile/pubspec.yaml', 'apps/server/package.json',
      'CHANGELOG.md', 'tools/check-release.mjs', '.github/workflows/ci.yml'],
    run: () => run('node tools/check-release.mjs'),
  },

  mobile: {
    title: 'Flutter analyze and test',
    paths: ['apps/mobile/**', 'pubspec.yaml', 'pubspec.lock',
      '.github/workflows/ci.yml'],
    run: () =>
      checkFlutterVersion() &&
      run('flutter pub get') &&
      run('dart run melos bootstrap') &&
      run('dart run build_runner build', { cwd: MOBILE }) &&
      run('git diff --exit-code -- apps/mobile/lib/data/local/app_database.g.dart apps/mobile/lib/data/local/food_reference_database.g.dart') &&
      run('dart run tool/drift_schema_snapshots.dart --check', { cwd: MOBILE }) &&
      run('dart run tool/generate_design_tokens.dart', { cwd: MOBILE }) &&
      run('git diff --exit-code -- apps/mobile/lib/theme/design_tokens.g.dart') &&
      run('flutter analyze', { cwd: MOBILE }) &&
      run('flutter test test/performance/performance_budgets_test.dart', { cwd: MOBILE }) &&
      run('flutter test', { cwd: MOBILE }),
  },

  golden: {
    title: 'Golden-vector parity (TS + Dart)',
    paths: [
      'apps/server/src/analytics/**', 'apps/server/src/metric-reading-normalization.ts',
      'apps/server/src/agent-validation.ts', 'apps/server/src/agent-plan-capture.ts',
      'apps/server/src/agent-plan-tree-batch-write.ts',
      'apps/server/test/analytics.golden.test.mjs',
      'apps/server/test/metric-reading-normalization.golden.test.mjs',
      'apps/server/test/agent-validation.golden.test.mjs',
      'apps/server/test/agent-plan-capture.golden.test.mjs',
      'apps/server/test/nutrition-analytics.golden.test.mjs',
      'apps/server/src/agent-protocols.ts',
      'apps/server/test/effect-window.golden.test.mjs',
      'apps/server/src/protocol-plan.ts',
      'apps/server/test/protocol-plan.golden.test.mjs',
      'apps/server/src/barcode-candidates.ts',
      'apps/server/test/barcode-candidates.golden.test.mjs',
      'apps/server/src/food-history.ts',
      'apps/server/test/food-history.golden.test.mjs',
      'apps/server/src/meal-history.ts',
      'apps/server/test/meal-history.golden.test.mjs',
      'apps/server/src/timezone.ts',
      'apps/server/test/timezone.test.mjs',
      'apps/server/test/training-progress.golden.test.mjs',
      'apps/server/test/progress-measure.golden.test.mjs',
      'apps/server/test/metric-trend.golden.test.mjs',
      'apps/server/src/compound-purposes.ts',
      'apps/server/test/compound-purposes.golden.test.mjs',
      'apps/server/src/lab-results.ts',
      'apps/server/src/data/lab-test-catalogue.generated.ts',
      'apps/server/test/lab-results.golden.test.mjs',
      'apps/server/src/exercise-memory.ts',
      'apps/server/test/exercise-memory.golden.test.mjs',
      'apps/server/src/agent-plan-materialize.ts',
      'apps/server/test/agent-plan-materialize.golden.test.mjs',
      'apps/server/package.json', '.node-version',
      'apps/mobile/lib/domain/**', 'apps/mobile/lib/features/body_tracker/**',
      'apps/mobile/test/domain/**', 'apps/mobile/test/features/body_tracker/**',
      'apps/mobile/pubspec.yaml', 'pubspec.yaml', 'pubspec.lock',
      'packages/golden-vectors/**', 'pnpm-workspace.yaml', 'pnpm-lock.yaml',
      'tsconfig.base.json', '.github/workflows/ci.yml',
    ],
    pnpm: true,
    run: () =>
      checkFlutterVersion() &&
      run('flutter pub get') &&
      run('corepack pnpm --filter @perennia/server test:golden-vectors') &&
      runDartGoldenRunners(),
  },

  contract: {
    title: 'Contract drift',
    paths: ['apps/server/**', 'apps/mobile/assets/seeds/platform_exercises.json',
      'apps/mobile/assets/seeds/usda_foods.json',
      'apps/mobile/lib/api/**', 'apps/mobile/pubspec.yaml',
      'packages/contract/**', 'tools/generate-server-platform-exercise-seed.mjs',
      'tools/exercise-substitutes/**', 'tools/data/exercise-substitutes/**',
      'apps/mobile/assets/seeds/platform_exercise_substitutes.json',
      'tools/platform-exercise-focus.mjs',
      'tools/data/platform-exercise-focus-overrides.json',
      'tools/generate-server-usda-food-seed.mjs',
      'packages/lab-catalogue/**', 'tools/generate-lab-test-catalogue.mjs',
      'apps/mobile/lib/domain/labs/lab_test_catalogue.generated.dart',
      'apps/server/src/data/lab-test-catalogue.generated.ts',
      '.node-version', 'package.json', 'pnpm-workspace.yaml',
      'pnpm-lock.yaml', 'tsconfig.base.json', '.github/workflows/ci.yml'],
    pnpm: true,
    run: () =>
      run('node tools/generate-server-platform-exercise-seed.mjs --check') &&
      run('node tools/exercise-substitutes/build.mjs --check') &&
      run('node tools/platform-exercise-focus.mjs --check') &&
      run('node tools/generate-server-usda-food-seed.mjs --check') &&
      run('node tools/generate-lab-test-catalogue.mjs --check') &&
      run('corepack pnpm --filter @perennia/contract check:drift'),
  },

  js: {
    title: 'JS workspace checks',
    paths: JS_PATHS,
    pnpm: true,
    db: true,
    run: (databaseUrl) =>
      run('corepack pnpm js:typecheck') &&
      run('corepack pnpm js:test', { env: { DATABASE_URL: databaseUrl } }),
  },

  sync: {
    title: 'Sync convergence simulation',
    paths: JS_PATHS,
    pnpm: true,
    db: true,
    run: (databaseUrl) =>
      run('corepack pnpm --filter @perennia/server test:sync-convergence', {
        env: { DATABASE_URL: databaseUrl },
      }),
  },

  workflow_lint: {
    title: 'Workflow lint (best-effort)',
    paths: ['.github/workflows/**'],
    run: () => {
      let ran = false;
      let ok = true;
      if (have('actionlint')) {
        ran = true;
        ok = run('actionlint') && ok;
      } else {
        console.log('  ⚠ actionlint not installed — skipping workflow lint');
      }
      return ran ? ok : 'skip';
    },
  },
};

// ---- path-filter matching (for --changed) ----------------------------------

function matchGlob(file, pattern) {
  if (pattern.endsWith('/**')) {
    const prefix = pattern.slice(0, -3);
    return file === prefix || file.startsWith(prefix + '/');
  }
  return file === pattern;
}

function changedFiles() {
  const base = capture('git merge-base HEAD main');
  if (!base.ok) {
    console.log('  ⚠ could not find merge-base with `main` — running all selected jobs');
    return null;
  }
  const sets = [
    capture(`git diff --name-only ${base.out} HEAD`),
    capture('git diff --name-only HEAD'),
    capture('git ls-files --others --exclude-standard'),
  ];
  const files = new Set();
  for (const s of sets) {
    if (!s.ok) continue;
    for (const f of s.out.split('\n')) if (f.trim()) files.add(f.trim());
  }
  return files;
}

// ---- Postgres lifecycle ----------------------------------------------------

function pidAlive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return err.code === 'EPERM'; // exists, owned by someone else
  }
}

// Remove a Postgres container and its data. The image declares an anonymous data
// volume, and `docker rm -f` without `-v` leaves it behind even for a `--rm`
// container, so every run would leak one database's worth of disk.
function removePostgres(container) {
  capture(`docker rm -fv ${container}`);
}

// Remove containers whose owning run is gone (killed by Ctrl-C or a crash, so
// its `finally` never ran). Containers of live runs are left alone.
function sweepOrphanedPostgres() {
  const list = capture(
    `docker ps -a --filter label=${PG_OWNER_LABEL} --format "{{.ID}} {{.Labels}}"`,
  );
  if (!list.ok) return;
  const owner = new RegExp(`(?:^|,)${PG_OWNER_LABEL.replace('.', '\\.')}=(\\d+)`);
  for (const line of list.out.split('\n')) {
    const [id, labels = ''] = line.trim().split(/\s+(.*)/);
    const pid = owner.exec(labels)?.[1];
    if (id && pid && !pidAlive(Number(pid))) removePostgres(id);
  }
}

function startPostgres() {
  console.log(`\n▸ Starting ephemeral Postgres (${PG_IMAGE}) as ${PG_CONTAINER}…`);
  sweepOrphanedPostgres();
  removePostgres(PG_CONTAINER); // a dead run that had our pid
  const up = run(
    `docker run -d --rm --name ${PG_CONTAINER} --label ${PG_OWNER_LABEL}=${process.pid} ` +
    `-e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres ` +
    `-e POSTGRES_DB=${PG_BOOTSTRAP_DB} -p 127.0.0.1::5432 ${PG_IMAGE}`,
  );
  if (!up) throw new Error('Failed to start Postgres container (is Docker running?)');

  // `docker port` prints the binding, e.g. "127.0.0.1:61234".
  const port = capture(`docker port ${PG_CONTAINER} 5432/tcp`);
  const match = port.ok && /:(\d+)\s*$/m.exec(port.out.split('\n')[0]);
  if (!match) throw new Error(`Could not read Postgres host port: ${port.out}`);
  pgPort = Number(match[1]);
  console.log(`  host port ${pgPort}`);

  // The postgres:*-alpine entrypoint starts a TEMPORARY server to run init
  // scripts, then RESTARTS into the real one. `pg_isready` transiently succeeds
  // against that temporary instance, so a single green check can land right
  // before the restart drops the connection — surfacing as intermittent
  // "Failed query: CREATE SCHEMA" during the first test's migrations. Require
  // several CONSECUTIVE successful real SQL round-trips (spanning the restart
  // window) before declaring the DB ready.
  process.stdout.write('  waiting for Postgres to accept connections');
  const requiredConsecutive = 4;
  let consecutive = 0;
  for (let i = 0; i < 90; i++) {
    // A real query (not just pg_isready) confirms the server is truly serving.
    const ok = capture(
      `docker exec ${PG_CONTAINER} psql -U postgres -d ${PG_BOOTSTRAP_DB} -tAc "select 1"`,
    ).ok;
    if (ok) {
      consecutive += 1;
      if (consecutive >= requiredConsecutive) {
        console.log(' ✓');
        return;
      }
    } else {
      consecutive = 0;
    }
    process.stdout.write('.');
    sleep(500);
  }
  throw new Error('Postgres did not become ready in time');
}

// Hand a job the equivalent of a freshly provisioned service container: an empty
// database of its own. Recreating (rather than truncating) keeps this honest as
// the schema grows — there is no table list to keep in step — and the suites
// already migrate from empty, because that is what hosted CI hands them.
function resetDatabase(job) {
  const db = dbNameFor(job);
  // FORCE (Postgres 13+) evicts connections a crashed earlier run left behind,
  // which would otherwise wedge the drop.
  capture(
    `docker exec ${PG_CONTAINER} psql -U postgres -d ${PG_BOOTSTRAP_DB} ` +
    `-c "DROP DATABASE IF EXISTS ${db} WITH (FORCE)"`,
  );
  const created = capture(
    `docker exec ${PG_CONTAINER} psql -U postgres -d ${PG_BOOTSTRAP_DB} ` +
    `-c "CREATE DATABASE ${db}"`,
  );
  if (!created.ok) {
    throw new Error(`Failed to create a clean database for the ${job} job`);
  }
}

function stopPostgres() {
  removePostgres(PG_CONTAINER);
}

// ---- GitHub publish (commit status + sticky PR comment) --------------------
// Commit statuses and issue comments are plain REST calls — NOT billed like
// Actions minutes. So we run the gate locally and publish the verdict to the
// PR ourselves: a ✓/✗ `ci-local` check plus a sticky results comment.

const COMMENT_MARKER = '<!-- ci-local-summary -->';

// Token comes from git's credential helper (same one `git push` uses); never printed.
function githubToken() {
  const res = spawnSync('git', ['credential', 'fill'], {
    input: 'protocol=https\nhost=github.com\n\n',
    encoding: 'utf8',
  });
  if (res.status !== 0) return null;
  const m = (res.stdout || '').match(/^password=(.*)$/m);
  return m && m[1] ? m[1].trim() : null;
}

function ownerRepo() {
  const r = capture('git remote get-url origin');
  if (!r.ok) return null;
  const m = r.out.replace(/\.git$/, '').match(/github\.com[/:]([^/]+)\/([^/]+)$/);
  return m ? `${m[1]}/${m[2]}` : null;
}

async function ghApi(token, method, path, body) {
  const res = await fetch(`https://api.github.com${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'prn-ci-local',
      ...(body ? { 'Content-Type': 'application/json' } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try { json = text ? JSON.parse(text) : null; } catch { json = text; }
  return { ok: res.ok, status: res.status, json };
}

function buildComment(selected, results, state, sha) {
  const icon = { passed: '✅', failed: '❌', skipped: '⏭️' };
  const rows = selected.length
    ? selected.map((n) => `| \`${n}\` | ${icon[results[n]]} ${results[n]} |`).join('\n')
    : '| _(none)_ | no jobs matched the changed paths |';
  return [
    COMMENT_MARKER,
    `## 🧪 Local CI gate — ${state === 'success' ? '✅ passed' : '❌ failed'}`,
    '',
    'Ran via `pnpm ci:local` on a developer machine (GitHub Actions credits exhausted this cycle).',
    '',
    '| Job | Result |',
    '|---|---|',
    rows,
    '',
    `<sub>commit \`${sha.slice(0, 7)}\` · ${new Date().toISOString()} · published locally, not a GitHub Actions run</sub>`,
  ].join('\n');
}

async function publishToPr(selected, results, { token, repo, prOverride, dryRun }) {
  const owner = repo.split('/')[0];
  let pr = null;
  if (prOverride) {
    const r = await ghApi(token, 'GET', `/repos/${repo}/pulls/${prOverride}`);
    if (r.ok) pr = r.json;
    else console.log(`  ⚠ could not load PR #${prOverride} (${r.status})`);
  } else {
    const branch = capture('git rev-parse --abbrev-ref HEAD').out;
    const r = await ghApi(token, 'GET', `/repos/${repo}/pulls?head=${owner}:${branch}&state=open`);
    if (Array.isArray(r.json) && r.json.length) pr = r.json[0];
  }
  const sha = pr ? pr.head.sha : capture('git rev-parse HEAD').out;

  const failedJobs = selected.filter((n) => results[n] === 'failed');
  const passed = selected.filter((n) => results[n] === 'passed').length;
  const skipped = selected.filter((n) => results[n] === 'skipped').length;
  const state = failedJobs.length ? 'failure' : 'success';
  const description = (failedJobs.length
    ? `Failed: ${failedJobs.join(', ')}`
    : selected.length
      ? `${passed} passed, ${skipped} skipped — local gate`
      : 'No jobs matched changed paths — local gate'
  ).slice(0, 140);

  const status = { state, context: 'ci-local', description, target_url: pr ? pr.html_url : undefined };
  const comment = buildComment(selected, results, state, sha);

  if (dryRun) {
    console.log(`\n  [dry-run] would POST /repos/${repo}/statuses/${sha.slice(0, 7)}`);
    console.log(`  [dry-run] status: ${JSON.stringify(status)}`);
    console.log(`  [dry-run] ${pr ? `would upsert comment on PR #${pr.number}` : 'no PR for branch — comment skipped'}`);
    console.log('  [dry-run] comment body:\n' + comment.split('\n').map((l) => '    ' + l).join('\n'));
    return;
  }

  const st = await ghApi(token, 'POST', `/repos/${repo}/statuses/${sha}`, status);
  console.log(st.ok
    ? `  ✓ posted ${state} status (context: ci-local) to ${sha.slice(0, 7)}`
    : `  ⚠ status post failed (${st.status}): ${JSON.stringify(st.json).slice(0, 200)}`);

  if (!pr) {
    console.log('  ℹ no open PR for this branch — skipped the summary comment.');
    return;
  }
  const list = await ghApi(token, 'GET', `/repos/${repo}/issues/${pr.number}/comments?per_page=100`);
  const existing = Array.isArray(list.json)
    ? list.json.find((c) => typeof c.body === 'string' && c.body.includes(COMMENT_MARKER))
    : null;
  const cr = existing
    ? await ghApi(token, 'PATCH', `/repos/${repo}/issues/comments/${existing.id}`, { body: comment })
    : await ghApi(token, 'POST', `/repos/${repo}/issues/${pr.number}/comments`, { body: comment });
  console.log(cr.ok
    ? `  ✓ ${existing ? 'updated' : 'posted'} summary comment on PR #${pr.number}`
    : `  ⚠ comment ${existing ? 'update' : 'post'} failed (${cr.status})`);
}

// ---- main ------------------------------------------------------------------

const argv = process.argv.slice(2);
const flags = new Set();
const requested = [];
let prOverride = null;
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--pr') { prOverride = argv[++i]; continue; }
  if (a.startsWith('--pr=')) { prOverride = a.slice('--pr='.length); continue; }
  if (a.startsWith('--')) { flags.add(a); continue; }
  requested.push(a);
}

if (flags.has('--list')) {
  console.log('Jobs:');
  for (const [name, j] of Object.entries(JOBS)) {
    console.log(`  ${name.padEnd(10)} ${j.title}${j.db ? '  [needs Postgres]' : ''}`);
  }
  process.exit(0);
}

const unknown = requested.filter((n) => !JOBS[n]);
if (unknown.length) {
  console.error(`Unknown job(s): ${unknown.join(', ')}\nKnown: ${Object.keys(JOBS).join(', ')}`);
  process.exit(2);
}

let selected = requested.length ? requested : Object.keys(JOBS);

if (flags.has('--changed')) {
  const changed = changedFiles();
  if (changed) {
    selected = selected.filter((name) =>
      JOBS[name].paths.some((p) => [...changed].some((f) => matchGlob(f, p))));
    console.log(`▸ --changed: ${selected.length ? selected.join(', ') : '(no jobs match the changed paths)'}`);
  }
}

if (flags.has('--skip-db')) {
  selected = selected.filter((name) => !JOBS[name].db);
}

// --no-run: publish a verdict without executing anything. With no jobs this
// records an honest "no jobs affected" success — useful for docs-only PRs.
if (flags.has('--no-run')) {
  selected = [];
}

if (!selected.length && !flags.has('--publish')) {
  console.log('\nNothing to run. ✓');
  process.exit(0);
}

const needsDb = selected.some((name) => JOBS[name].db);
const results = {};
let dbStarted = false;

try {
  if (selected.some((name) => JOBS[name].pnpm)) {
    console.log('\n▸ Installing JS dependencies (pnpm install --frozen-lockfile)…');
    if (!run('corepack pnpm install --frozen-lockfile')) {
      throw new Error('pnpm install failed');
    }
  }
  if (needsDb) {
    startPostgres();
    dbStarted = true;
  }
  for (const name of selected) {
    const job = JOBS[name];
    console.log(`\n${'═'.repeat(70)}\n▶ ${name} — ${job.title}\n${'═'.repeat(70)}`);
    let outcome;
    try {
      if (job.db) resetDatabase(name);
      outcome = job.run(job.db ? dbUrlFor(name) : undefined);
    } catch (err) {
      console.error(`  ✖ ${err.message}`);
      outcome = false;
    }
    results[name] = outcome === 'skip' ? 'skipped' : outcome ? 'passed' : 'failed';
  }
} finally {
  if (dbStarted) {
    console.log('\n▸ Tearing down Postgres…');
    stopPostgres();
  }
}

console.log(`\n${'═'.repeat(70)}\nSummary\n${'═'.repeat(70)}`);
const mark = { passed: '✓', failed: '✖', skipped: '–' };
for (const name of selected) {
  console.log(`  ${mark[results[name]]} ${name.padEnd(10)} ${results[name]}`);
}
if (flags.has('--publish')) {
  console.log('\n▸ Publishing result to GitHub…');
  const token = githubToken();
  const repo = ownerRepo();
  if (!token) console.log('  ⚠ no GitHub token from git credential helper — skipping publish.');
  else if (!repo) console.log('  ⚠ could not determine owner/repo from origin — skipping publish.');
  else await publishToPr(selected, results, { token, repo, prOverride, dryRun: flags.has('--dry-run') });
}

const failed = selected.filter((n) => results[n] === 'failed');
if (failed.length) {
  console.log(`\n✖ CI gate FAILED: ${failed.join(', ')}`);
  process.exit(1);
}
console.log('\n✓ CI gate passed locally.');
