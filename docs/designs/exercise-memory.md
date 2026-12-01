# Exercise Memory

*   **Author:** Leonardo Pinheiro
*   **Status:** Current
*   **Date:** 2026-12-01

Read with: [CONTEXT.md](../../CONTEXT.md) (terms), [ARCHITECTURE.md](../../ARCHITECTURE.md)
(layering, contract, sync), [AGENTS.md](../../AGENTS.md) (invariants, spec rules),
[DESIGN.md](../../DESIGN.md) (UI). This spec revises parts of
[Plan-Guided Logging](plan-guided-logging.md) and [Workout Feedback](workout-feedback.md);
each revised passage is listed in the Detailed Implementation Plan.

## Overview

When a lifter is about to log a set, the Training Screen should already hold the
load they lifted for that set last time, in the same plan. They then repeat it,
back off, or add a little. Load is how progress is measured, so load comes from
what the lifter did, not from a plan.

This spec makes three changes:

1.  **One rule for memory.**
    *   **Memory** is the Sets of the exercise's **Last Session**, paired with
        today's Planned Sets by **Set Ordinal**: today's set 1 takes last
        time's set 1, set 2 takes set 2, and so on.
    *   The Last Session is the most recent earlier Workout from the same
        Workout Template that included the exercise. If there is none, it is
        the exercise's most recent earlier Workout, whatever its Template Link.
    *   One golden-vectored rule decides this, in the app and on the server.
    *   It runs when Planned Sets are created: at materialize, at Replace,
        at Add round, and for the first Set of an exercise that has none.
2.  **A Workout Template stops holding load.**
    *   A Template records the plan's shape: which exercises, how many sets,
        the Exercise Groups, and target reps, duration and distance.
    *   Nothing writes load into a Template any more, and every reader ignores
        a load that is already stored there.
3.  **The Finish summary's Update row follows structure only.**
    *   It offers an update only when exercises or sets were added or removed,
        or Exercise Group membership changed.
    *   Accepting merges that structure into the Template. Existing exercise
        entries keep their targets: the day's performed reps and loads never
        overwrite them.

## The Problem

Reported on 2026-11-26: after repeating a Template Workout, most exercises'
Planned Sets showed the Template's stored loads, not the loads from the
previous session of that Template. The code confirms it. Four faults combine
to cause it:

1.  **A Template's stored numbers win over history.**
    *   Materialize writes each Planned Set with values fixed at that moment.
        The Track form shows the Current Set's stored values, and looks at
        history only when no Planned Set is left.
    *   A **fixed** Prescription always resolves to the Template's own numbers.
        Fixed is the editor's default, and the only mode capture ("save
        workout as template") creates.
    *   So a Template captured weeks ago keeps showing the loads from the day
        it was captured, unless the lifter accepts the Update row after every
        session.
2.  **One remembered Set is copied into every Planned Set.**
    *   A copy-previous Prescription takes the single most recent completed
        Set of the exercise and fills every Planned Set with it. Replace does
        the same.
    *   A pyramid of 80 kg × 8, 80 kg × 8, 75 kg × 7 comes back as three sets
        of 75 kg × 7.
3.  **"Last time" is computed three different ways.** The app and the server
    can already pick different reference Sets:

    | Reader | Orders by | Filters it lacks |
    |---|---|---|
    | Mobile materialize | the Set's `performedAt` | deleted Workouts, the current Workout, Sets whose dimensions differ from the exercise's |
    | Training Screen prefill, Replace, Add round | Workout start, then Set position | none of those three. It returns one Set, the last of the previous Workout, often a back-off set |
    | Server materialize | `performed_at` compared as text | all three, like mobile materialize |

    `performedAt` is not a reliable order: the app stamps Planned Sets with
    their creation time, and the server leaves the field empty.
4.  **No reader knows which plan a past Workout followed.** Every Workout
    materialized from a Template has a Template Link, but no memory reader uses
    it. Bench Press as the second exercise of one Template cannot be told apart
    from Bench Press opening another.

**A fifth, related fault: the Update row.**
*   **It appears after almost every session.** It compares loads exactly
    against fixed Prescriptions, so it reports a change after nearly every
    progressive session.
*   **Its wording hides what it does.** The reporter believed it never
    appeared. Their data shows otherwise: on a Workout that differed on eight
    exercises, the Finish summary did show the row. Its label,
    `Update "<template name>"`, does not say that it updates the saved
    workout, so it was not recognised. The wording is fixed separately, as a
    Workout Feedback change. This spec changes what triggers the row.
*   **Accepting it does the wrong thing.** It replaces the Template with a
    capture of the Workout, which turns the day's performed reps into targets
    and resets every Exercise Group's rounds to 1.

## Goals

*   **Load comes from memory.**
    *   Each Planned Set's load is the load of the same-ordinal Set of the
        exercise's Last Session.
    *   This holds for every exercise, whatever its Prescription's mode, and
        whether or not it is in an Exercise Group.
*   **Targets come from the plan.**
    *   The form shows a Prescription's target reps, duration or distance.
    *   A lifter who did something different changes the field before Log
        set.
    *   What they log never changes an existing exercise entry's targets.
*   **No target means memory for every dimension.** This covers a Prescription
    without targets, a replacement exercise, and an exercise added during a
    Workout: each takes reps, duration and distance from memory too, set by
    set.
*   **One rule, two languages.**
    *   The Last Session, the pairing and the per-dimension fill are defined
        once.
    *   Golden vectors check them in Dart and in TypeScript.
    *   App materialize, agent materialize, Replace, Add round and the first
        Set of an exercise all use them.
*   **A first session asks for load once.**
    *   With no history, the load is empty, never a silent 0 kg.
    *   The first load the lifter types fills the later empty loads.
    *   Log set on an exercise whose type has a load dimension asks for a load
        instead of logging a Set without one.
*   **A Template holds no load.**
    *   The editor, capture, the Update merge and agent plan writes never write
        one.
    *   Every reader ignores a stored one.
    *   An agent write that sends one is rejected with a named rule.
*   **The Update row follows structure only.**
    *   It is offered when an exercise was added or removed, when the number of
        Counted Sets of an exercise changed, or when Exercise Group membership
        changed.
    *   Accepting it merges that structure into the Template.
*   **Logging stays fast.**
    *   Log set never runs the memory query, so it still confirms within one
        frame.
    *   A repeat set stays two taps: open the exercise, then Log set.

## Non-Goals

*   **Deriving memory on every read.** Memory is resolved into stored Planned
    Sets when they are created, as Planned Set values are today (Alternative
    A).
*   **Routine or Cadence slot as a memory key.** The Template already separates
    one plan from another (Alternative B).
*   **A best or heaviest Set.** See Alternative E.
*   **A "Last" hint beside the plan.** See Alternative I.
*   **Adjusting a remembered load.** Memory does not change a load for a
    different rep target or for time elapsed. The lifter corrects it with one
    edit.
*   **Dropping the stored load columns now.**
    *   Writers stop setting load and readers ignore it. The columns are
        dropped later (Alternative F).
    *   Readers must ignore a stored load whatever happens to the columns:
        Undo images, archive restores and the sync queue's pending entries can
        all bring one back.
*   **Load in Templates for agents.**
    *   An agent can no longer plan a session's loads in a Template.
    *   It can still write loads onto a Workout's Planned Sets after
        materialize, with `batchWriteAgentWorkout`.
    *   If the lifter performs those Sets, they become the next session's
        memory. DESIGN.md describes the app as a logbook for what was done,
        not a programme that prescribes loads.
*   **Exercise order as structure.** Reordering during a Workout, for example
    because a machine is taken, never triggers the Update row.
*   **Rest, Not done Sets, unlogged Planned Sets, performed reps and load as
    structure.** None of them trigger the Update row.
*   **Auto-finish offering the update.** An auto-finished Workout shows no
    Finish summary. Its update stays available from the Workout menu's
    **Update saved workout**.
*   **Warm-up sets.** The app has no warm-up concept. A warm-up logged against
    the first Planned Set counts as ordinal 1, both today and when it is
    remembered.
*   **Auto-progression** ("add 2.5 kg next time").
*   **Remembered Rest.** It keeps its own rule and its own reader.
*   **The Update row's wording.** That is a Workout Feedback change, made
    separately.

## Open Questions

None.

## Critical User Journeys (CUJs)

Example data:
*   The Template "Push A" has Bench Press as one fixed Prescription, 3 sets
    with a target of 8 reps.
*   Last Monday's Push A Workout logged Bench Press as 80 kg × 8, 80 kg × 8
    and 75 kg × 7.

### CUJ 1: Repeat a Template Workout

*   **Given**: Push A was last performed on Monday, as above.
*   **When**: The lifter materializes Push A today and opens Bench Press.
*   **Then**:
    *   The Planned Sets read 80 kg × 8, 80 kg × 8 and 75 kg × 8: loads from
        Monday, set by set, and reps from the target.
    *   The form shows 80 kg × 8, and Log set logs it in two taps.

### CUJ 2: Same exercise, different Template

*   **Given**: Bench Press was logged on Wednesday in "Push B", at 90 kg.
*   **When**: The lifter materializes Push A.
*   **Then**: The loads are Monday's (80 kg, 80 kg, 75 kg), not Wednesday's,
    because the same-Template Last Session wins.

### CUJ 3: More planned sets than last time

*   **Given**: Push A now plans 4 sets. Monday had 3 Performed Sets.
*   **When**: The lifter materializes Push A.
*   **Then**: Sets 1 to 3 take Monday's loads. Set 4 takes Monday's last load,
    75 kg.

### CUJ 4: Fewer planned sets than last time

*   **Given**: Push A plans 2 sets. Monday had 3.
*   **When**: The lifter materializes Push A.
*   **Then**: Sets 1 and 2 take 80 kg. Monday's third Set is not added: the
    Template decides how many sets there are.

### CUJ 5: First time ever

*   **Given**: The lifter has never logged Bench Press.
*   **When**: They materialize Push A and open Bench Press.
*   **Then**:
    *   The Planned Sets read "– kg × 8", and the load field is empty.
    *   Log set with the field empty shows "Enter a load" and logs nothing.
    *   They type 60 and log set 1. Sets 2 and 3 take 60 kg.

### CUJ 6: Built on the spot

*   **Given**: A Workout with no Template Link. Kettlebell Swing was last
    logged two weeks ago as 24 kg × 15, then 24 kg × 15.
*   **When**: The lifter adds Kettlebell Swing and opens it.
*   **Then**:
    *   The form shows 24 kg × 15. Load and reps both come from memory,
        because there is no target.
    *   After Log set, the form keeps the values just logged, as today.

### CUJ 7: Replace an exercise

*   **Given**: Push A is in progress, and Bench Press has 3 Planned Sets and
    no Performed Sets. Cable Fly was last logged, in Push A, as 15 kg × 12,
    15 kg × 12 and 12.5 kg × 12.
*   **When**: The lifter replaces Bench Press with Cable Fly.
*   **Then**:
    *   Cable Fly gets 3 Planned Sets from memory: 15 kg × 12, 15 kg × 12 and
        12.5 kg × 12.
    *   Rests and the Exercise Group are kept, as today.

### CUJ 8: A load typed today wins over memory

*   **Given**: The Planned Sets of CUJ 1: 80 kg, 80 kg and 75 kg.
*   **When**: The lifter changes set 1 to 82.5 kg and logs it.
*   **Then**:
    *   Set 2 takes 82.5 kg: carry-forward moves a changed load to later Sets
        that held the same load.
    *   Set 3 keeps 75 kg.
    *   No memory query runs during Log set.

### CUJ 9: Fewer reps than the target

*   **Given**: Set 1 of CUJ 1 shows 80 kg × 8.
*   **When**: The lifter manages 6, changes the reps and logs.
*   **Then**:
    *   Set 1 is logged as 80 kg × 6.
    *   Sets 2 and 3 keep 8: a missed rep against a target carries nothing.
    *   The Template still says 8.

### CUJ 10: Finish after structural changes

*   **Given**: In Push A today, the lifter added Dips, added a fourth Bench
    Press set, and swiped away one Triceps Pushdown Planned Set.
*   **When**: They finish.
*   **Then**: The Finish summary shows the Update row. Accepting it:
    *   appends Dips at the end of Push A, with its performed reps as targets
        and no load;
    *   makes Bench Press 4 sets, the new set taking the last set's target;
    *   removes one Triceps Pushdown set;
    *   changes no other target, and keeps every Exercise Group's rounds.

### CUJ 11: Finish after a normal session

*   **Given**: The lifter used heavier loads, missed reps on two sets, left one
    Planned Set unlogged, marked one Not done, and reordered two exercises.
*   **When**: They finish.
*   **Then**: There is no Update row.

### CUJ 12: An agent materializes a Workout

*   **Given**: An agent calls `materializeAgentWorkoutTemplate` for Push A,
    with the history of CUJ 1.
*   **When**: The server materializes it.
*   **Then**:
    *   The Planned Sets equal what the app writes in CUJ 1. Both sides pass
        the same golden vectors.
    *   An agent that sends a Prescription with a non-null load to
        `batchWriteAgentPlanTree` gets HTTP 422 with rule
        `prescription_load_forbidden`.

### CUJ 13: Undo brings back a Template load

*   **Given**: Push A's Bench Press Prescription once stored 100 kg. A later
    save stored it without load.
*   **When**: The lifter undoes that save, or restores an older archive. Either
    one writes the 100 kg back.
*   **Then**: Materialize, divergence, the Template preview and agent reads
    ignore it. CUJ 1 is unchanged.

### CUJ 14: Kill and reopen

*   **Given**: Push A was materialized (CUJ 1), and set 1 was logged at
    82.5 kg (CUJ 8).
*   **When**: The app is killed and reopened.
*   **Then**:
    *   The Planned Sets and the form are as they were before the kill:
        82.5 kg, 82.5 kg and 75 kg.
    *   Memory lives in the stored Planned Sets, so nothing is re-derived.

## Technical Plan (Architecture)

### Flow

```text
        history: Sets, Workouts, Template Links
                         |
          memory query (one fetch per side; filters only by
          exercise, deleted and completed; never orders)
                         |
                         v
     +-------------------------------------------+
     |  rememberSets          (pure, m45)        |
     |  -> tier, source Workout, Last Session Sets|
     +-------------------------------------------+
                         |
                         v
     +-------------------------------------------+
     |  plannedValuesFor      (pure, m45)        |
     |  blocks + memory -> values per Planned Set |
     +-------------------------------------------+
        |             |              |
   materialize     Replace      Add round, and the first Set
   (app, server)   (app)        of an exercise with none (app)
        |
        v
   stored Planned Sets  ->  Track form, carry-forward, Today, agents
```

Memory is resolved once, when Planned Sets are created, and stored in them.
Log set reads only the stored Planned Sets.

### 1. The Last Session: `rememberSets`

A pure function with the same contract in Dart and TypeScript. All filtering
and ordering happens inside it. The query that fetches its input (section 3)
may filter only by exercise id, not deleted and completed, and never orders.
The app may read those candidates in steps (section 3) when every step's
answer is provably the one over all of them; the SQL still decides nothing.

**Types.** These are shown as Dart; TS uses the same names in camelCase.

| Type | Fields |
|---|---|
| `MemoryWorkoutRef` | `id: String?` (null at materialize, before the Workout exists), `startedAt: DateTime`, `workoutTemplateId: String?` |
| `MemoryCandidateWorkout` | `id: String`, `startedAt: DateTime`, `deleted: bool`, `workoutTemplateId: String?` (from its Template Link that is not deleted) |
| `MemoryCandidateSet` | `id: String`, `workoutId: String`, `position: int`, `deleted: bool`, `completed: bool`, `values: LoggedSet` |
| `RememberedSets` | `tier: template \| exercise \| none`, `sourceWorkoutId: String?`, `sets: List<LoggedSet>` (the Last Session Sets, in order) |

**Definitions.**

*   **Timestamps** are compared as UTC instants truncated to whole seconds, on
    both sides. Drift stores seconds; the server stores milliseconds.
*   **A qualifying set:**
    *   not deleted;
    *   completed;
    *   its dimension ids are exactly the exercise's current ones
        (`sameDimensionIds`).

    A Set logged under an older Exercise Type, or without a load on a load
    exercise, does not qualify.
*   **An eligible Workout:**
    *   not deleted;
    *   not the current Workout;
    *   `startedAt` strictly before the current Workout's;
    *   holds at least one qualifying set of the exercise.
*   **Template tier.** When the current Workout has a `workoutTemplateId`, take
    the eligible Workout with the latest `startedAt` among those linked to that
    same Template id.
*   **Exercise tier.** When the current Workout has no Template Link, or the
    Template tier finds no eligible Workout, take the eligible Workout with
    the latest `startedAt`.
*   **`none`** only when both tiers find nothing.
*   **Ties** on `startedAt` go to the greater Workout id, compared as a plain
    string, by code unit.
*   **Last Session Sets** are the chosen Workout's qualifying sets of the
    exercise, in plan order: `position`, then `id` by code unit.
    *   Agent-written Sets with equal positions fall back to id order.
    *   A replacement exercise inside a Template's Workout uses the same rule:
        its Template tier is the earlier Workouts of that Template that
        included the replacement.

**Set Ordinal.** A 1-based position:
*   among one exercise's Performed Sets in a Workout, or among the Planned
    Sets being created for it;
*   counted across all of the exercise's Prescriptions, in Template order.

Planned Set ordinal k pairs with Last Session Set k (list element k − 1). If
that Set doesn't exist, it pairs with the last Last Session Set. If `tier` is
`none`, it has no memory. Planned Sets carry no side, so unilateral exercises
pair without regard to side.

Worked example:

| Last Session's Sets of the exercise, in plan order | Last Session Sets | Today's Planned Sets, ordinals 1 / 2 / 3 / 4 |
|---|---|---|
| 80 kg × 8 done, 80 kg × 8 done, one Not done, 70 kg × 10 done | 80×8, 80×8, 70×10 | 80×8 / 80×8 / 70×10 / 70×10 |
| 80 kg × 8 done | 80×8 | 80×8 / 80×8 / 80×8 / 80×8 |

A Not done or unlogged Planned Set leaves no gap. In the first row, ordinal 3
takes 70 kg: the pairing shifts (see Risks).

### 2. From Prescriptions and memory to values: `plannedValuesFor`

A pure function in both languages, golden-vectored in m45.

```text
plannedValuesFor(
  blocks: List<PlannedBlock>,      // PlannedBlock { targets: LoggedSet?, repeat: int, restAfter: Duration? }
  dimensions: List<DimensionId>,
  memory: RememberedSets,
  firstOrdinal: int = 1,
) -> List<PlannedSetValues>        // PlannedSetValues { values: LoggedSet, restAfter: Duration? }
```

The blocks unroll in order. Each resulting Planned Set takes the next ordinal,
starting at `firstOrdinal`. Each dimension of the exercise's current type is
filled by one rule:

1.  **The block's target** for that dimension, if it has one. A Template never
    supplies a load target, and any stored load is dropped before the blocks
    are built.
2.  **Otherwise the paired memory value,** with its stored unit and entered
    text, unconverted.
3.  **Otherwise a placeholder:**
    *   load is **absent**: the Planned Set has no load dimension;
    *   reps, duration and distance are `"0"`, in repetition, second and
        kilometer.

**How each source maps to blocks:**

| Source | Blocks |
|---|---|
| A fixed Prescription | its targets: reps, duration, distance, or none |
| A copy-previous Prescription | no targets |
| Replace, an added exercise, Add round | one block with no targets |

**Why load is absent, not 0.**
*   0 kg is a real load (nothing added).
*   `validateSetValues` already accepts a missing dimension, and the Set stays
    self-describing: it records what is known.

### 3. Where memory runs

| Call site | Side | Behaviour |
|---|---|---|
| Materialize | App `TemplateMaterializeRepository`; server `agent-plan-materialize.ts` | One fetch for all of the Template's exercises, then `rememberSets` and `plannedValuesFor` for each exercise. `current` is `MemoryWorkoutRef(null, now, template.id)`, built before the Workout row is written; the write order is unchanged. Replaces `_lastPerformedValuesByExerciseId` and the server's history read |
| Replace | App `WorkoutExerciseRepository.replace` | The moved Planned Sets are one block with no targets, of the old Planned Set count, in order. Each keeps its old position and `plannedRestAfter`, as today |
| Add round | App, Training Screen | A member with no Sets in this Workout gets ordinal 1 from `resolveFirstSetValues`, with no rest, as today. A member with Sets copies its last Set, as today |
| Add set | App, Training Screen | Unchanged. It copies this Workout's last Set of the exercise, or the form's values and rest when the exercise has no Sets |
| Track form with no Current Set | App, Training Screen | See below |

**The Track form with no Current Set** shows, in order of preference:

1.  The values last logged in this visit. A **visit** runs from opening the
    exercise's Training Screen to leaving it.
2.  When the exercise has no Sets in this Workout: ordinal 1 from
    `resolveFirstSetValues`, in its stored units. A `"0"` reps, duration or
    distance placeholder (nothing remembered) shows as an empty field, as
    it did before, so a sparse Set never logs a zero nobody typed.
    `PlannedSetValues.placeholders` names those dimensions; a remembered
    `"0"` (0 km last time) is a real value and shows as `0`.
3.  Otherwise: the exercise's last Set in this Workout.

`resolveFirstSetValues` runs once, when the exercise opens. One rule, one
source per case: Add set and the form never disagree.

**The memory query.**
*   **App (Drift).** Select the exercise's Sets that are not deleted and are
    completed, joined to their Workouts and left-joined to the active Template
    Link of each.
*   **Server (Postgres).** The same shape over the jsonb payload columns.
    `started_at` is read as `timestamptz` and passed as an instant.
*   **Both sides.** Materialize fetches every exercise of the Template in one
    query. All filtering and ordering beyond the query's filters happens in
    `rememberSets`.
*   **App, read in steps.** One query over every candidate reads too slowly
    for `exerciseOpenMemoryBudget` on the 50k-set fixture, so
    `rememberSetsFor` reads them in two steps:
    1.  One query lists each exercise's candidate Workouts (the same joins and
        filters), with no Sets.
    2.  It reads the Sets Workout by Workout, in batches that start at 4 and
        double, and runs `rememberSets` after each batch on every candidate
        Workout and the Sets read so far. It stops when the answer is not
        `none`, or every Workout is read.

    The read order makes each early answer the one over all candidates:
    *   When `current` has a Template id, its linked Workouts come first.
    *   Then the rest, each group latest first by `rememberSets`' own rule
        (`compareMemoryCandidateWorkoutsLatestFirst`).

    A Workout not yet read is older than every Workout read in its group.
    Neither tier can then pick differently. The server reads in one query.
*   **Two active Template Links.** A Workout has at most one active Template
    Link. Should a sync race leave two, the link with the smallest id, by
    code unit, gives the Workout's Template id, on both sides and for
    `current` as for candidates. The loaders apply this before
    `rememberSets`, so m45 does not cover it; repository tests do.

### 4. Carry-forward with an absent load

`carryForwardFor` (`plan_logging.dart`) gains one rule, which mirrors the
placeholder rule for reps:

*   When the Set being logged had no load and the form now has one, every
    later Planned Set of the exercise with no load takes that load.
*   This is a new rule. The existing load rule compares two stored loads and
    does nothing when the stored load is absent.

Everything else is unchanged:
*   A changed load carries to later Planned Sets that held the same stored
    load.
*   A rep missed against a target carries nothing.
*   The absent-load carry shows the existing "later sets updated" message
    (Plan-Guided Logging, carry-forward).

### 5. Log set and Update with an empty load

The rule:
*   **Applies to:** an exercise whose type has a load dimension.
*   **Trigger:** the load field is empty, or holds only whitespace or ".".
*   **Result:** Log set, and Update of a Performed Set, write nothing. The load
    field gets focus, and a Notice reads "Enter a load".

This is a form rule, not a validation rule:
*   The shared Set validation module is unchanged. The agent API and import
    may still write a Set without a load.
*   Such a Set does not qualify for memory (section 1).

### 6. Load leaves Workout Templates

**Writers that stop setting load.** Each writes the `load_*` columns or keys
as null:
*   the Template editor, which shows no load field;
*   capture, which strips load before merging adjacent Sets into blocks, so
    80 kg × 8 then 70 kg × 8 becomes "2 × 8 reps";
*   the Update merge (section 7);
*   `batchWriteAgentPlanTree`, `captureAgentWorkoutTemplate` and
    `updateAgentWorkoutTemplateFromWorkout`.

**Readers that ignore load:**
*   materialize, app and server;
*   divergence;
*   the Template preview and the Prescription summary;
*   agent reads. `AgentPlanPrescription.load` is removed from the read
    contract in this release: the app is pre-1.0, the release is a minor bump,
    and a field that is always null tells agents nothing.

**What stays the same.** The Drift columns, the server jsonb keys, the sync
shape, `SYNC_PROTOCOL_VERSION` (2) and the archive format are unchanged.
*   A load that comes back through Undo, an archive restore or a pending queue
    entry is stored as it arrives, and every reader ignores it.
*   Loads disappear from rows as each Template is next saved.

**Modes.** The `mode` column and wire field are unchanged:
*   a **fixed** Prescription may hold targets for reps, duration and distance,
    or none ("3 sets");
*   a **copy-previous** Prescription holds none.

The editor's mode toggle now only shows or hides the target fields.

**The write rule.** `prescription_load_forbidden` is a hard-reject rule.

*   **Where it lives.** It sits in the shared plan validation module, as
    `validatePrescriptionWrite` (Dart) and `validateAgentPrescriptionWrite`
    (TS). Each runs the existing Prescription check, then rejects a
    Prescription whose `values.load` is present and not null.
    *   `null` or a missing key passes, so an agent's read-modify-write
        succeeds.
    *   Issue, in the existing issue shape in `errors` (the hard tier):
        `{field: "values.load", dimension: null, rule:
        "prescription_load_forbidden", message: "Workout Templates hold no
        load.", limit: "null"}`.
*   **It runs on a write:** every Prescription in a create or update request,
    before the request merges with stored rows.
    *   Callers: the editor save, `WorkoutTemplateRepository.addPrescription`
        and `updatePrescription`, and `batchWriteAgentPlanTree` request items.
*   **It never runs on stored rows.** Not on the batch write's re-check of
    sibling rows, materialize, capture, archive import or sync.
    *   One old stored row must not block every later write to its Template.
*   **The request schema.** `AgentPrescriptionValuesSchema` is
    Prescription-only. It declares `load` as optional, described as
    "Not accepted: Workout Templates hold no load", so the rule can name it.
    *   Without the declaration, a strict schema would fail with a generic
        parse error, and a loose one would silently drop the field.

### 7. Divergence and the Update merge

**Divergence** compares structure only: `template_divergence.dart`, and its TS
twin in `agent-plan-capture.ts`.

*   **Input.** `WorkoutStructure` lists the Workout's Workout Exercises in
    order, each with its **Counted Set** count and its Exercise Group
    membership.
    *   Counted Sets are the exercise's Sets in the Workout that are not
        deleted, performed or planned. A Not done or unlogged Planned Set
        still counts; a swiped-away Planned Set is deleted and does not.
    *   `WorkoutStructure` is built from rows, not from `captureWorkout`.
*   **Added:** an exercise in the Workout and not in the Template.
*   **Removed:** an exercise entry whose exercise has no Workout Exercise in
    the Workout, or one with zero Counted Sets.
*   **Changed:** both present, and the number of Counted Sets differs from the
    entry's planned count (the sum of `repeat`).
*   **Groups changed:** membership differs. Groups are compared by
    `_groupKeySet`, the sorted member exercise ids, as today. Rounds are never
    compared.
*   **Replace after logging.** If the old exercise kept Performed Sets, it
    stays in the Workout with fewer Counted Sets: it is "changed", and the new
    one is "added". If it kept none, Replace deleted it: it is "removed", and
    the new one is "added".
*   **Never compared:** values, load, reps, rest and exercise order. Today's
    comparison of rest goes away.
*   **Agent contract.** The `AgentPlanDivergence` shape is unchanged.
    `changedExercises` now means "number of sets changed".

**Update merge.** `mergeStructureIntoTemplate(TemplateMergeSnapshot,
WorkoutStructure) -> TemplateStructureComparison` is pure and
golden-vectored. It returns the divergence and the `TemplateMergePlan`
together, so the Finish summary's row and the Update write always agree.

*   **`TemplateMergeSnapshot`** extends today's `TemplateContentSnapshot` with:
    *   the entry id and position of each exercise entry;
    *   the id, position, mode, targets, repeat and rest of each Prescription;
    *   the id, name, color, rounds and members of each Template Group.
*   **`TemplateMergePlan`** is an ordered list of operations:
    *   `growRepeat(prescriptionId, n)`: on the entry's last Prescription,
        when the number of sets went up by n, so the new sets take that
        Prescription's targets.
    *   `shrinkFromEnd(entryId, n)`: when the number of sets went down by n.
        Sets come off the last Prescription first, deleting a Prescription
        that reaches 0 and moving to the one before. This is a simplification:
        swiping away set 1 removes a set from the end.
    *   `removeEntry(entryId)`: a removed exercise.
    *   `appendEntry(exerciseId, blocks)`: an added exercise, appended at the
        end of the Template in Workout order.
        *   Its blocks are capture's blocks for its Sets, with load stripped:
            performed values for Performed Sets, planned values for Planned
            Sets. Mode is fixed.
        *   An added exercise with no Sets gets one fixed Prescription,
            repeat 1, with no targets.
    *   `keepGroup(groupId)`: membership unchanged; rounds kept.
    *   `writeGroup(groupId?, members, name, color)`: a changed or new group,
        with name and color from the Workout's group and rounds 1.
    *   `dissolveGroup(groupId)`: a group left with fewer than 2 members.
*   **What it never touches:** the targets, modes, rests and notes of existing
    entries, and the order of existing entries.
*   **Op order.** The plan lists its operations in this order:
    `dissolveGroup` (Template group order), `removeEntry` (Template order),
    `growRepeat` or `shrinkFromEnd` (Template order), `appendEntry` (Workout
    order), `writeGroup` (Workout group order), `keepGroup` (Template group
    order).
*   **Pairing.** Entries pair with Workout Exercises by exercise id.
*   **One exercise twice.** A Template holds an exercise at most once, and
    the app adds a Workout Exercise for an exercise already in the Workout
    by returning the existing row. A Workout can still hold one exercise
    twice through sync or Replace. Such a Workout has no Update: the app's
    divergence and Update both resolve to `null` (no Update row, no
    write), and the server rejects it with 422
    `capture_exercise_id_duplicate`, as capture does.
*   **Group members resolve** to the first entry of their exercise that the
    plan does not remove, in Template order, then to an appended one, on
    both sides.
*   **Group matching.** A Workout group whose membership key equals a
    Template group's is `keepGroup`. Any other Workout group is `writeGroup`
    with the id of the first Template group, by position, that is not yet
    matched and shares at least one member exercise; otherwise its id is
    null. A Template group matched by neither is dissolved. Keeps are
    matched before rewrites.
*   **Groups count surviving members.** A Workout group counts only members
    that stay in the Template (not removed for zero Counted Sets), and a
    Workout group with fewer than 2 of them is no group, for both the
    comparison and the merge.
*   **Growing an entry with no Prescription.** `growRepeat` carries a null
    Prescription id: add one fixed Prescription with no targets and repeat
    n.
*   **Planned at zero.** An entry whose planned count is 0 is not removed
    for having 0 Counted Sets; it is unchanged.
*   **Appended blocks.** `appendEntry` strips load from each Set first, then
    collapses adjacent Sets with equal values and equal planned rest, so a
    load pyramid at fixed reps becomes one block.
*   **How it is applied.** `TemplateDivergenceRepository` applies the plan
    through the existing per-row methods, each called with one shared
    `batchId`, so Undo reverses the whole merge:
    *   `addExercise`, `removeExercise`;
    *   `addPrescription`, `updatePrescription`, `removePrescription`;
    *   `createTemplateGroup`, `updateTemplateGroup`, `dissolveTemplateGroup`.

    It does not use `_replaceContent`, which drops notes and ids, and
    `_replaceContent` is deleted with its last caller. Every Prescription it
    writes has a null load.
    *   **Write order.** Dissolve groups; archive the members that leave a
        rewritten group, so `removeExercise` and `updateTemplateGroup` do
        not refuse them; remove entries; grow or shrink; append (an
        appended exercise may be archived since the Workout, as capture
        allowed); write groups; keep groups (no write).
    *   **Historical-fact validation.** Every Prescription the merge writes
        is validated as capture validates it: a fixed Prescription against
        its own dimensions, not the exercise's current Exercise Type, so a
        Workout logged before its Exercise Type changed still merges, on
        the app as on the agent surface.
    *   **A revived entry starts empty.** `addExercise` revives an archived
        Template Exercise for the same exercise, and `removeExercise`
        leaves its Prescriptions active; the merge archives a revived
        entry's Prescriptions in the same batch before adding the appended
        blocks, so the entry plans exactly the Workout's sets.
    *   **Positions.** The app's per-row methods renumber positions as they
        go (dissolving a group renumbers the groups after it). The server
        writes rows directly: it leaves gaps where entries were removed and
        appends at the largest position plus 1. Both orders are the same;
        only the numbers differ, and nothing reads them as counts.
    *   **Undo.** One batch can write a row more than once: dissolving two
        groups renumbers the group after both. `undoBatch` checks such a
        row for staleness only against its last entry in the batch, then
        reverses every entry in reverse order as before.

Update stays an explicit action: the Finish summary's Update row, the Workout
menu's **Update saved workout**, or `updateAgentWorkoutTemplateFromWorkout`
for agents.

### Invariants touched

*   **Sets are self-describing.**
    *   A Planned Set with no load stores exactly what is known.
    *   Remembered values keep their stored units.
    *   A Set logged under an older Exercise Type is skipped by memory, never
        changed.
*   **Derived analytics are computed, never stored.**
    *   Memory is not an analytic. It is the plan's values for today's Planned
        Sets, chosen when they are created, as copy-previous already is.
    *   Nothing else is stored, and nothing is recalculated later.
*   **Local writes never block; a set save confirms within one frame.**
    *   The memory query runs inside the existing local transactions of
        materialize, Replace and Add round, and once when an exercise opens.
    *   Log set never runs it.
    *   Budgets cover both runs (Non-Functional Requirements).
*   **Sync is silent LWW.** No sync shape change. A stored Template load is
    harmless, because every reader ignores it.
*   **Restore and import are merge-only.** Unchanged.
*   **One shared two-tier validation module.**
    *   `prescription_load_forbidden` is a hard-reject rule in the shared
        module, in both languages, with golden vectors. It is applied to
        writes and never to stored rows (section 6).
    *   The empty-load guard (section 5) is a form rule.
*   **No behavioral analytics.** None added.
*   **A Workout is a session; archive, not delete; Training Day is derived.**
    Not touched.

### Agent surface

| Operation | MCP tool | Change | Contract diff |
|---|---|---|---|
| `materializeAgentWorkoutTemplate` | `agent_materialize_workout_template` | Uses `rememberSets` and `plannedValuesFor` | Description: "Each Planned Set's load comes from the exercise's Last Session, set by set; empty when it was never performed." |
| `batchWriteAgentPlanTree` | `agent_batch_write_plan_tree` | Rejects a non-null Prescription load | New 422 rule `prescription_load_forbidden`. Request `values` uses the new `AgentPrescriptionValues`, whose optional `load` is described as not accepted |
| `captureAgentWorkoutTemplate` | `agent_capture_workout_template` | Writes no load | Description |
| `updateAgentWorkoutTemplateFromWorkout` | `agent_update_workout_template_from_workout` | Structural merge | Description; `changedExercises` description |
| `getAgentWorkoutTemplate`, `listAgentWorkoutTemplates` | `agent_get_workout_template`, `agent_list_workout_templates` | No load | `AgentPlanPrescription.load` removed |

No new operation is added. Agents read history directly, as today. Parity
means an agent materialize and an app materialize write the same Planned Sets.

### Validation and analytics consequence

*   **New hard-reject rule** `prescription_load_forbidden`. Its vectors go in
    `m33-plan-validation`, as cases with `"check": "write"`. No soft-warn rule
    changes.
*   **New vector `m45-exercise-memory`:** candidate rows in; `rememberSets`
    and `plannedValuesFor` output out.
*   **Revised vectors:**
    *   `m34-plan-materialize`: each exercise takes a `RememberedSets` instead
        of one `lastPerformedValues`.
    *   `m34-plan-divergence`: v2, a structural comparison plus
        `TemplateMergePlan`.
    *   `m33-workout-capture`: v2, without load.
    *   `m33-plan-validation`: the new rule.
*   **No analytics computation changes.** PRs, e1RM, volume and Progress
    Measure read Performed Sets.

### Terms (CONTEXT.md)

*   **New:**
    *   **Last Session:** for one Exercise and one current Workout, the most
        recent earlier Workout, not deleted, that holds a completed Set of the
        Exercise with its current dimensions. The same Workout Template's
        Workouts come first, then any Workout. Derived, never stored.
    *   **Set Ordinal:** a Set's 1-based position among one Exercise's
        Performed Sets in a Workout, or among the Planned Sets being created
        for it, in plan order and across all of its Prescriptions.
    *   **Counted Sets:** an Exercise's Sets in a Workout that are not
        deleted, performed or planned.
*   **Revised:**
    *   **Prescription:** "target reps, duration or distance (fixed), or none
        (copy-previous); never load". The example becomes "3 × 8 reps, rest
        180 s".
    *   **Planned Set:** "holds the plan's targets and the values remembered
        from the Last Session; its load may be absent".
    *   **Materialize:** "load and untargeted values come from the Last
        Session, by Set Ordinal".
    *   **Workout Template:** "prescribed sets and targets, never load".
    *   **Template Link:** besides provenance, it selects the Last Session.
*   **Unchanged:** Remembered Rest keeps its own "most recent" rule, and its
    entry says so.

## Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Undo, archive restore or a pending queue entry brings back a Template load | A stale load could reappear in the plan | Every reader ignores Template load (CUJ 13). Covered by tests on materialize and divergence |
| Not done sets and warm-ups shift the pairing | Ordinal k can take a back-off or a working load from a different slot | Accepted: the shift is visible in the Planned Sets and costs one edit. Plan-slot pairing (Alternative L) handles neither case better |
| An exercise-tier load meets a different rep target | 90 kg chosen for 5 reps appears on a 12-rep target | Accepted: the Template tier covers repeated Templates; the lifter edits once (Non-Goals) |
| The Update row goes unrecognised | Lifters never update their Templates | The row's wording is fixed separately in Workout Feedback |
| PR 3 saves Templates without load while divergence still compares values | The Update row appears after every session | PR 2 and PR 3 land in the same release |

## Alternatives Considered

### Alternative A: Derive memory on every read, never store it in Planned Sets

*   **Pros**: The form always reflects the newest history, including a Workout
    logged on another device between materialize and logging.
*   **Cons**:
    *   A Planned Set still needs values, and every option breaks something:
        *   zeros make carry-forward treat every Set as a placeholder;
        *   the plan's values give two sources of truth, the row and the
            form;
        *   no values fail Set creation.
    *   The Navigation Panel, the Template preview and agents all read stored
        Planned Set values, and each would need a second path.
    *   Agents would need a new read operation.
*   **Reason for Rejection**: High cost for a narrow gain. Resolving at
    creation, as copy-previous already does, gives one stored value that every
    reader shares.

### Alternative B: Key memory by Routine and Cadence slot

*   **Pros**: Matches how lifters talk ("last Monday's chest day").
*   **Cons**:
    *   `slot` is null for a Routine without a Cadence.
    *   A slot can hold several Templates.
    *   A weekly slot is a weekday, so moving the day loses its memory.
    *   Editing a rotating Cadence renumbers slots, and Template Links are
        references, so old Workouts would point at the wrong slot.
*   **Reason for Rejection**: An exercise appears at most once per Workout, so
    the Template already separates one plan from another. Progress Overview
    already matches Workouts by Template.

### Alternative C: Memory wins unless the Template was edited after its last session

*   **Pros**: A coach's deliberate fixed loads stay meaningful.
*   **Cons**:
    *   Load stays in Templates, so divergence keeps comparing it, and the
        Update row keeps appearing after progressive sessions.
    *   Any Template edit, even to a note, would switch memory off until the
        next session.
*   **Reason for Rejection**: Superseded. Load is not part of the plan.

### Alternative D: Make copy-previous the default and match by ordinal

*   **Pros**: The smallest change, with no contract change.
*   **Cons**:
    *   Existing captured fixed Templates, the main source of the report, stay
        broken.
    *   Load stays in Templates.
*   **Reason for Rejection**: It fixes only new Templates. Its useful part,
    ordinal pairing, is in this spec.

### Alternative E: Fill from the heaviest Set or the Progress Measure best

*   **Pros**: One clear number per exercise.
*   **Cons**:
    *   It has no meaning for reps-only, timed, distance or completion-only
        exercises.
    *   It runs backwards under assisted Load Mode.
    *   Copied into every Set, it flattens a pyramid.
*   **Reason for Rejection**: Ordinal pairing keeps each Set's own load and
    works for every dimension.

### Alternative F: Remove load from stored Prescriptions now

Drop the columns, strip the jsonb keys, and transform pushes.

*   **Pros**: No dead data.
*   **Cons**:
    *   Undo images, archive restores and pending queue entries would keep
        writing load back, so readers must ignore it anyway.
    *   A push transform would make the pushing device's copy differ from the
        server's, which ARCHITECTURE.md rules out (no domain work at push).
    *   Dropping a column or deleting jsonb keys is irreversible.
*   **Reason for Rejection**: Writers stop and readers ignore, so lifters see
    the same result with nothing irreversible. The column drop comes later.

### Alternative G: Reject Template loads at sync

*   **Pros**: Load stops entering stored data.
*   **Cons**: Sync does no domain validation, by design, and a rejected push
    stalls the device's queue.
*   **Reason for Rejection**: It breaks sync over a value every reader already
    ignores.

### Alternative H: Keep Update as a capture-replace, minus load

*   **Pros**: Reuses capture; adds no merge logic.
*   **Cons**:
    *   Accepting the row would still turn the day's performed reps into
        targets.
    *   It would reset group rounds and drop entry notes.
*   **Reason for Rejection**: Performed reps must not overwrite existing
    targets. The merge handles only counts and membership.

### Alternative I: Show a "Last" hint beside the plan

*   **Pros**: The lifter sees last time's reps next to today's target.
*   **Cons**: Read when the exercise opens, while Planned Sets are resolved at
    creation, so the two can disagree. The load it would show is already in
    the Planned Set.
*   **Reason for Rejection**: Not needed for the reported problem. It can come
    back with a rule for disagreement.

### Alternative J: A stored per-exercise "last values" table

*   **Pros**: Cheap reads.
*   **Cons**: It stores derived data, which AGENTS.md forbids, and needs
    repair when history is edited, deleted or synced late.
*   **Reason for Rejection**: An invariant violation.

### Alternative K: A load override when an agent materializes

An optional map of loads on `materializeAgentWorkoutTemplate`.

*   **Pros**: Agents could plan a deload.
*   **Cons**: A new contract field nobody has asked for, when agents can
    already write loads onto Planned Sets after materialize.
*   **Reason for Rejection**: Built only for a speculative need (YAGNI: "you
    aren't gonna need it"). Listed under Future Improvements.

### Alternative L: Pair by plan slot instead of Set Ordinal

Count Not done and unlogged Planned Sets as slots, so set 3 always pairs with
last time's set 3.

*   **Pros**: A Not done set leaves a gap instead of shifting the later Sets.
*   **Cons**:
    *   The gap needs its own rule: absent, the last Set, or skip.
    *   Sets added during a Workout have no slot.
    *   It still mis-pairs warm-ups.
*   **Reason for Rejection**: More rules, and it fixes neither of the cases it
    targets.

## Non-Functional Requirements

*   **Performance.** Two new budgets, both on the existing 50k-set fixture in
    `apps/mobile/test/performance/performance_budgets_test.dart`:
    *   `materializeTemplateBudget = Duration(milliseconds: 300)`: materialize
        a 10-exercise Template, the whole transaction.
    *   `exerciseOpenMemoryBudget = Duration(milliseconds: 100)`:
        `resolveFirstSetValues` for one exercise.

    The existing Log set budget (`setSaveConfirmationFrameBudget`, 16 ms) must
    stay green. Server materialize is an agent call, not a gym-floor path, so
    it gets no budget and no new index.
*   **Rollout.**
    *   Three pull requests, in the order of the Detailed Implementation Plan.
    *   PR 1 also removes the editor's load field, so it can ship on its own.
    *   PR 2 and PR 3 land before the same release tag: once Templates are
        saved without load, divergence must compare structure only.
*   **Backward compatibility.** No Drift schema version, server migration,
    sync shape or archive format changes.
    *   Older app builds still parse and display Planned Sets without a load.
    *   Agent clients see `AgentPlanPrescription.load` disappear, which the
        CHANGELOG states.
*   **Rollback.**
    *   PR 1 and PR 2 revert cleanly.
    *   After PR 3 (and PR 1's editor change), saved Templates no longer hold
        load. A revert cannot restore those loads, except from the Activity
        Log before-images. The release notes say that stored Template loads
        are ignored and then cleared on save.
*   **Accessibility.**
    *   The "–" placeholder has the semantics label "no load yet".
    *   The "Enter a load" Notice is announced as a live region.
    *   Focus moves to the load field, which keeps its 48 dp target.
    *   The Template editor without a load field is checked at 2.0 text
        scale.
*   **Security and privacy.** No new data leaves the device, and no new logs
    carry values.
*   **Observability.**
    *   In debug builds, `rememberSets` callers log the tier and the source
        Workout id, without values, through `debugPrint`.
    *   A `prescription_load_forbidden` rejection is visible in the 422
        response body. The agent request log records no rule ids, and this
        spec adds none.

### Additional Resources

*   [Plan-Guided Logging](plan-guided-logging.md): the Track form, Log set,
    carry-forward, Add set, Add round and Replace, which this spec revises.
*   [Workout Feedback](workout-feedback.md): the Finish summary and its Update
    row.
*   [Progress Overview](progress-overview.md): it already matches Workouts by
    Template.

### Future Improvements

*   **Drop the Prescription load columns.** Needs a Drift version, a server
    migration and a sync note.
*   **A materialize load override for agents** (Alternative K).
*   **A "Last" hint** (Alternative I).
*   **Warm-up sets.** A warm-up concept would let Set Ordinals skip them.

## Detailed Implementation Plan

Paths are from the repository root. Items are numbered across all three PRs.

As built, the PRs also touched files their items do not name:
*   PR 1: `apps/mobile/lib/data/repositories/settings_repository.dart` and
    `apps/server/src/index.ts` (the renamed memory loader types).
*   PR 2: `apps/mobile/lib/data/repositories/training_repositories.dart`
    (`undoBatch` staleness, section 7),
    `apps/mobile/lib/data/repositories/workout_template_repository.dart`
    (the per-row merge writes) and
    `apps/mobile/lib/data/repositories/workout_capture_repository.dart`
    (`loadStructure`).
*   The drift follow-up: `exercise_memory.dart` and `training_screen.dart`
    (`PlannedSetValues.placeholders`), `template_divergence_repository.dart`
    (one exercise twice; group member resolution), `training_repositories.dart`
    (`rememberSetsForWorkout` link tie-break) and
    `agent-skills/perennia/references/api-operations.md`.

### PR 1: The memory rule, where it runs, and no load in the editor

Verifies: Verification Plan items V1, V2, V3, V5, V6, V7, V8.

#### Item 1. `apps/mobile/lib/domain/training/exercise_memory.dart` (Create)

*   **Type / Scope**: Pure Dart domain module.
*   **Proposed Changes**:
    *   The types of Technical Plan section 1, `PlannedBlock` and
        `PlannedSetValues`.
    *   The functions `rememberSets` and `plannedValuesFor` (sections 1 and
        2). The ordinal pairing is a private helper.
    *   `compareMemoryCandidateWorkoutsLatestFirst`, the order `rememberSets`
        picks the latest by, for the app's stepped read (section 3).
    *   `const exerciseMemoryGoldenSchemaVersion = 1`.
    *   A library docstring stating the Last Session rule, and why the
        filtering lives here and not in SQL.

#### Item 2. `apps/mobile/lib/domain/training/training_dimensions.dart` (Modify)

*   **Type / Scope**: Pure domain.
*   **Proposed Changes**:
    *   Move `_sameDimensionIds` out of `training_repositories.dart` and
        publish it here as `sameDimensionIds`.
    *   Add a plan-order comparator for `MemoryCandidateSet`: position, then id
        by code unit, the same rule as `compareSetsInPlanOrder`.

#### Item 3. `apps/mobile/lib/data/repositories/training_repositories.dart` (Modify)

*   **Type / Scope**: Repository.
*   **Proposed Changes**:
    *   **Add** `LoggedSetRepository.rememberSetsFor({required MemoryWorkoutRef
        current, required Iterable<String> exerciseIds}) ->
        Future<Map<String, RememberedSets>>`: the query of section 3, read
        in steps as section 3 describes, then `rememberSets` for each
        exercise.
    *   **Add** `rememberSetsForWorkout(String workoutId, Iterable<String>
        exerciseIds)`, which reads the Workout and its active Template Link
        to build `current`.
    *   **Add** `resolveFirstSetValues(String workoutId, String exerciseId) ->
        Future<PlannedSetValues?>`, ordinal 1 from `plannedValuesFor` with one
        block that has no targets. It logs the tier and source in debug
        builds.
    *   **Remove** `findLatestPriorForExercise` and
        `_findLatestPriorForExercise`, and replace `_sameDimensionIds` with
        `sameDimensionIds`.
    *   **`WorkoutExerciseRepository.replace`**, in the step that moves Planned
        Sets: the new Planned Sets take `plannedValuesFor` over one block with
        no targets, with repeat set to the old Planned Set count, from
        `rememberSetsForWorkout`. Each keeps its old position and rest.
        Update the docstring.

#### Item 4. `apps/mobile/lib/domain/training/template_materialize.dart` (Modify)

*   **Type / Scope**: Pure domain.
*   **Proposed Changes**:
    *   `MaterializeExerciseInput` takes a `RememberedSets memory`.
        `MaterializePrescriptionInput.lastPerformedValues` is removed.
        `fixedValues` becomes `targets`, with load dropped.
    *   Each exercise's Sets come from one `plannedValuesFor` call over its
        Prescriptions as blocks, replacing `List.filled`.
    *   Remove `zeroLoggedSetFor` and `defaultLoadUnit` from the input.
    *   Add `const templateMaterializeGoldenSchemaVersion = 2`.

#### Item 5. `apps/mobile/lib/data/repositories/template_materialize_repository.dart` (Modify)

*   **Type / Scope**: Repository.
*   **Proposed Changes**:
    *   Before `workoutSessions._create`, call `rememberSetsFor` with
        `MemoryWorkoutRef(null, localNow, template.id)` for the Template's
        exercise ids. The write order is unchanged.
    *   Remove `_lastPerformedValuesByExerciseId`.
    *   Strip load from each Prescription's values when building blocks.

#### Item 6. `apps/mobile/lib/domain/training/plan_logging.dart` (Modify)

*   **Type / Scope**: Pure domain.
*   **Proposed Changes**: Add the absent-load rule of section 4 to
    `carryForwardFor`, and update its docstring list.

#### Item 7. `apps/mobile/lib/features/training/widgets/training_screen.dart` and `apps/mobile/lib/features/exercise/widgets/exercise_page.dart` (Modify)

*   **Type / Scope**: Widgets.
*   **Proposed Changes**:
    *   Rename `initialPriorSet` to `initialFirstSetValues`
        (`PlannedSetValues?`) on `TrainingScreen` and `ExercisePage`.
        `_TrainingExerciseState.priorSet` becomes `firstSetValues`, read with
        `resolveFirstSetValues` when the exercise opens, and the state rebuild
        carries it.
    *   **`_loadForm` with no Current Set:** follow the three-step order in
        section 3.
        *   The values from `resolveFirstSetValues` keep their stored units
            (`unitsFromValues = true`).
        *   This fixes a bug: today the prefill takes the number from history
            and the unit from settings, so 185 lb shows as 185 kg. Replace the
            comment that calls this deliberate.
    *   **Add round:** a member with no Sets takes `resolveFirstSetValues`,
        replacing `findLatestPriorForExercise` and `zeroLoggedSetFor`.
    *   **Add set:** unchanged.
    *   **Log set and Update:** apply the empty-load guard of section 5. The
        Notice uses the existing rest-strip message row.
    *   **Set rows:** an absent load renders as described in item 9.

#### Item 8. `apps/mobile/lib/features/workout_templates/widgets/workout_template_editor_screen.dart` and `apps/mobile/lib/data/repositories/workout_template_repository.dart` (Modify)

*   **Type / Scope**: Widget and repository.
*   **Proposed Changes**:
    *   **Editor:**
        *   The Prescription editor offers target fields for reps, duration
            and distance, as the exercise's dimensions allow, and never load.
        *   With copy-previous, no target fields are shown; the helper text
            reads "Every value from last time".
        *   Fixed stays the default.
    *   **Repository:** `_validatePrescriptionDraft` replaces
        `exercise.type.accepts(values)` with a subset rule. A fixed
        Prescription's dimensions must be a subset of the exercise's
        dimensions without load, and no values is valid.
        `addPrescription` and `updatePrescription` write `load_*` as null.

#### Item 9. Every renderer of a Set with no load (Modify)

*   **Type / Scope**: Widgets and formatters.
*   **Proposed Changes**: On an exercise whose type has a load dimension, an
    absent load renders as `–` (U+2013) followed by the user's weight-unit
    label, as in "– kg × 8", each surface keeping its own load × reps
    separator. The unit is the unit setting's weight unit where the
    surface reads settings (the Training Screen, Exercise Overview), and the
    exercise's default load unit in the two plain-text formatters built in
    repositories (Today cards, Copy summary). These files:

    | File | Surface |
    |---|---|
    | `apps/mobile/lib/features/training/widgets/training_screen.dart` | Set rows (the Navigation Panel shows set counts, not values) |
    | `apps/mobile/lib/features/home/repositories/home_repository.dart` (`_formatSet`) | Today and Workout cards. It must stop dropping the values when load is null |
    | `apps/mobile/lib/features/analytics/widgets/exercise_overview_screen.dart` | History tab |
    | `apps/mobile/lib/domain/training/workout_share_summary.dart` | Copy summary |

    The `–` carries the semantics label `trainingNoLoadYet`: a row's spoken
    label reads "no load yet kg x 8".

#### Item 10. `apps/mobile/lib/l10n/app_en.arb` (Modify; regenerate with `flutter gen-l10n`)

*   **Type / Scope**: Localisation.
*   **Proposed Changes**: Add these keys:

    | Key | Text |
    |---|---|
    | `trainingEnterLoad` | "Enter a load" |
    | `trainingNoLoadPlaceholder` | "–" |
    | `trainingNoLoadYet` | "no load yet" |
    | `prescriptionCopyPreviousHelper` | "Every value from last time" |

#### Item 11. `apps/mobile/lib/features/workout_templates/widgets/prescription_summary.dart` (Modify)

*   **Type / Scope**: Widget.
*   **Proposed Changes**: The summary never shows load. Formats:

    | Case | Text |
    |---|---|
    | Reps target | "3 × 8 reps" |
    | Duration target | "3 × 60 sec" |
    | Distance target | "3 × 1 km" |
    | Several targets | Joined with " · ", as in "3 × 8 reps · 60 sec" |
    | No targets | "3 sets" |
    | Copy-previous | "3 sets · Copy previous values" |

    Units use the existing short unit labels (`trainingUnitLabel`, "sec" for
    seconds), as the rest suffix does. The rest suffix is unchanged:
    ", Rest after 90 sec", as in "3 × 8 reps, Rest after 90 sec". The
    parentheses around the values are dropped. Add the ARB keys `prescriptionSummarySets`
    and `prescriptionSummaryReps`. The summary appears in the Template picker
    preview (`template_picker_sheet.dart`) and the editor.

#### Item 12. `apps/server/src/exercise-memory.ts` (Create)

*   **Type / Scope**: TypeScript module.
*   **Proposed Changes**: Exports `rememberSets`, `plannedValuesFor`, and the
    types `MemoryWorkoutRef`, `MemoryCandidateWorkout`, `MemoryCandidateSet`,
    `RememberedSets`, `PlannedBlock` and `PlannedSetValues`, with the same
    fields as the Dart module.

#### Item 13. `apps/server/src/agent-plan-materialize.ts` (Modify)

*   **Type / Scope**: Agent operation.
*   **Proposed Changes**:
    *   `AgentPlanMaterializeStore.loadMaterializeHistory` becomes
        `loadMemoryCandidates(userId, exerciseIds) -> {workouts:
        MemoryCandidateWorkout[], sets: MemoryCandidateSet[]}`, and runs for
        every exercise of the Template.
    *   `AgentPlanMaterializePrescriptionInput.lastPerformedValues` is removed;
        each exercise takes `RememberedSets`.
    *   `zeroValuesForExercise` is replaced by `plannedValuesFor`.
    *   Prescription load is dropped when building blocks.
    *   Update the operation description (Agent surface table).

#### Item 14. `apps/server/src/agent-mcp.ts` (Modify)

*   **Type / Scope**: MCP descriptions.
*   **Proposed Changes**: Update the `agent_materialize_workout_template`
    description to match item 13.

#### Item 15. Golden vectors for PR 1

*   **`packages/golden-vectors/vectors/m45-exercise-memory.json` and
    `.schema.json` (Create).**
    *   Domain `exercise-memory`, schema version 1.
    *   Input: `current`, `exercise` (id, dimensions), `workouts`, `sets`,
        `blocks`, `firstOrdinal`.
    *   Output: `rememberedSets` and `plannedSetValues`.
    *   Encoding: timestamps are ISO-8601 UTC strings; an absent load is a
        missing `load` key.
    *   Cases:
        *   the Template tier wins over a newer Workout from another Template;
        *   the exercise tier when the Template never had the exercise;
        *   the exercise tier when the Workout has no Template Link;
        *   falling back past a Template Workout whose Sets were all Not done;
        *   a deleted Workout is ignored;
        *   a deleted Template Link is ignored;
        *   the current Workout is excluded;
        *   a later Workout is excluded;
        *   incomplete and deleted Sets are ignored;
        *   a dimension mismatch is skipped;
        *   a Set missing its load is skipped, so memory falls back;
        *   a `startedAt` tie broken by Workout id;
        *   timestamps truncated to seconds;
        *   more and fewer planned Sets than remembered;
        *   the Not done shift (the worked example);
        *   lb kept in lb;
        *   absent load with no history;
        *   targets vs no targets;
        *   two blocks with mixed targets;
        *   reps-only, duration, distance and completion-only exercises;
        *   position ties ordered by id;
        *   unilateral Sets.
*   **`packages/golden-vectors/vectors/m34-plan-materialize.json` and
    `.schema.json` (Modify).**
    *   Version 2. Each exercise takes `rememberedSets`, and `fixedValues`
        becomes `targets`.
    *   Every case whose input or expected output holds a load is rewritten.
    *   `copy-previous-falls-back-to-zero-values` becomes
        `untargeted-without-history-has-absent-load`. Its expected output: no
        load, and reps `"0"`.
    *   Add a fixed Prescription with a stored load, which is ignored.

#### Item 16. Runners, registries and CI for PR 1

*   **Create:**
    *   `apps/mobile/test/domain/exercise_memory_golden_test.dart`;
    *   `apps/server/test/exercise-memory.golden.test.mjs`;
    *   `apps/server/test/agent-plan-materialize.golden.test.mjs`, the pure
        m34-plan-materialize runner moved out of
        `agent-plan-materialize.test.mjs`. That file keeps its database tests
        in the `js` job.
*   **Modify:**
    *   `apps/mobile/test/domain/template_materialize_golden_test.dart`: v2.
    *   `apps/mobile/test/domain/golden_vector_ownership_test.dart`: add
        `exercise-memory` to `_dartRunnerByDomain`.
    *   `apps/server/test/agent-validation.golden.test.mjs`: add
        `exercise-memory` to `DOMAINS_OWNED_ELSEWHERE`, and update the
        `template-materialize` comment.
    *   `apps/server/package.json`: add `test/exercise-memory.golden.test.mjs`
        and `test/agent-plan-materialize.golden.test.mjs` to
        `test:golden-vectors`.
*   **Path filters.** In `.github/workflows/ci.yml` (job `golden_vectors`) and
    `tools/ci-local.mjs` (job `golden`), in the same commit, add:
    *   `apps/server/src/exercise-memory.ts`;
    *   `apps/server/src/agent-plan-materialize.ts`;
    *   `apps/server/test/exercise-memory.golden.test.mjs`;
    *   `apps/server/test/agent-plan-materialize.golden.test.mjs`.

#### Item 17. Contract regeneration for PR 1

*   Run `pnpm --filter @perennia/contract generate` for the materialize
    description change.
*   It regenerates `packages/contract/openapi.json`,
    `packages/contract/src/agent-client.ts`,
    `packages/contract/src/agent-skill-reference.ts`,
    `apps/mobile/lib/api/perennia_api_client.dart` and
    `agent-skills/perennia/references/api-operations.md`.
*   The `contract-drift` job checks all of them except
    `agent-skill-reference.ts`.

#### Item 18. Tests for PR 1

*   **`apps/mobile/test/data/template_materialize_repository_test.dart`**
    (in-memory SQLite):
    *   CUJs 1 to 5;
    *   the new Workout never remembers itself;
    *   a stored Prescription load is ignored (CUJ 13).
*   **`apps/mobile/test/data/training_repositories_test.dart`:**
    *   `rememberSetsFor` and `resolveFirstSetValues` against real rows;
    *   Replace (CUJ 7);
    *   replace the `findLatestPriorForExercise` tests and the
        `zeroLoggedSetFor` uses.
*   **`apps/mobile/test/data/workout_template_repository_test.dart`:**
    *   a fixed Prescription with only reps on a load-and-reps exercise saves;
    *   no values saves.
*   **`apps/mobile/test/domain/plan_logging_test.dart`:** absent-load carry
    (CUJ 5), pyramid carry (CUJ 8), and reps against a target (CUJ 9).
*   **`apps/mobile/test/features/training/training_screen_test.dart`:**
    *   the empty-load guard on Log set and on Update;
    *   the "–" rendering and its label;
    *   remembered units kept;
    *   the three-step form order;
    *   Add set unchanged;
    *   Add round source;
    *   a two-tap repeat with no "later sets updated" message;
    *   replace the `initialPriorSet` uses.
*   **`apps/mobile/test/features/workout_templates/workout_template_screens_test.dart`:**
    no load field, the copy-previous helper, and the editor at 2.0 text scale.
*   **`apps/mobile/test/data/exercise_memory_reopen_test.dart`** (Create):
    *   kill and reopen with
        `apps/mobile/test/support/kill_point_snapshot_interceptor.dart`, once
        after materialize and once after a Log set that carried a load
        (CUJ 14);
    *   asserts that Planned Sets and the form are identical to their state
        before each kill.
*   **`apps/mobile/test/performance/performance_budgets_test.dart` and
    `performance_budget_thresholds.dart`:** the two new budgets.
*   **`apps/server/test/agent-plan-materialize.test.mjs`:**
    *   rows matching one m45 case produce the m45 expected Planned Sets
        (CUJ 12);
    *   update the two store fakes to `loadMemoryCandidates`.

#### Item 19. Documents for PR 1 (Modify)

*   **`docs/designs/plan-guided-logging.md`.** Add a "Revised by [Exercise
    Memory](exercise-memory.md)" note at the top, and amend in place:
    *   the Overview sentence on planned zeros;
    *   the Goal "a missing value is typed once", to add absent load;
    *   the Non-Goal "unify the two last-session lookups", now done by this
        spec;
    *   the "With no Current Set" paragraph;
    *   Plan-Guided Logging's CUJs 4a and 13;
    *   the carry-forward rule list;
    *   the Add round source;
    *   Replace's step that moves Planned Sets;
    *   the Agent surface line on materialize.
*   **`CONTEXT.md`.** Add Last Session, Set Ordinal and Counted Sets. Revise
    Planned Set, Materialize, Prescription, Workout Template and Template
    Link, as in Technical Plan "Terms".
*   **`AGENTS.md`.** The Training Screen line "prefilled from the previous
    session or the plan" becomes "prefilled with the plan's targets and, set
    by set, the Last Session's values: load always, and every dimension the
    plan gives no target".
*   **`DESIGN.md`.** The Template editor's Prescription row loses its load
    field.
*   **`CHANGELOG.md`**, under `[Unreleased]`:
    *   Changed: "Planned sets take each set's load from the last time you did
        that saved workout, or from the exercise's last session when there is
        none."
    *   Changed: "A saved workout's sets no longer have a load field: it plans
        exercises, sets and target reps."
    *   Fixed: "A load logged in lb no longer shows as kg in the Track form."

### PR 2: Divergence and the Update merge

Verifies: V1, V2, V4.

#### Item 20. `apps/mobile/lib/domain/training/template_divergence.dart` (Modify)

*   **Type / Scope**: Pure domain.
*   **Proposed Changes**:
    *   The comparison of section 7: `WorkoutStructure` in, structural
        divergence out.
    *   Remove `_slotsDiverge`'s value and rest comparisons, and the
        copy-previous wildcard in `_slotsDiverge`.
    *   Add `TemplateMergeSnapshot`, `TemplateMergePlan` and
        `mergeStructureIntoTemplate`, replacing `TemplateUpdateContent`'s
        capture-replace.
    *   Set `templateDivergenceGoldenSchemaVersion = 2`, and rewrite the
        library docstring.

#### Item 21. `apps/mobile/lib/data/repositories/template_divergence_repository.dart` (Modify)

*   **Type / Scope**: Repository.
*   **Proposed Changes**:
    *   Build `WorkoutStructure` from rows: Workout Exercises, Counted Sets,
        and Exercise Group membership.
    *   Build `TemplateMergeSnapshot` from the Template.
    *   Apply `TemplateMergePlan` through the per-row methods with one
        `batchId` (section 7). Stop using `_replaceContent` for Update.

#### Item 22. `apps/server/src/agent-plan-capture.ts` and `apps/server/src/agent-mcp.ts` (Modify)

*   **Type / Scope**: Agent operations.
*   **Proposed Changes**:
    *   `compareAgentTemplateToWorkout` becomes the TS twin of the new
        comparison.
    *   `runAgentPlanUpdateFromWorkout` and
        `runAgentPlanUpdateFromWorkoutForAgent` apply the merge.
    *   Update the `changedExercises` and Update operation descriptions.
    *   Rewrite the `agent_update_workout_template_from_workout` description,
        which still says it replaces the Template with a capture.

#### Item 23. `packages/golden-vectors/vectors/m34-plan-divergence.json` and `.schema.json` (Modify)

*   **Type / Scope**: Golden vectors, v2.
*   **Proposed Changes**:
    *   Input: `TemplateMergeSnapshot` and `WorkoutStructure`.
    *   Output: `{divergence, mergePlan}`.
    *   Cases:
        *   loads, missed reps, a Not done set, an unlogged set and a reorder
            give no divergence (CUJ 11);
        *   an added exercise, an added set, a swiped-away set and a group
            change, with their merge plan (CUJ 10);
        *   Replace with and without logged Sets;
        *   zero Counted Sets;
        *   an added exercise with no Sets;
        *   two Prescriptions shrinking from the end;
        *   rounds kept for an unchanged group;
        *   a group left with one member dissolves.

#### Item 24. Runners, contract and tests for PR 2

*   **Runners.** `apps/mobile/test/domain/template_divergence_golden_test.dart`
    and `apps/server/test/agent-plan-capture.golden.test.mjs`: move the schema
    version assert to 2.
*   **Contract.** Run `pnpm --filter @perennia/contract generate`.
*   **`apps/mobile/test/data/template_divergence_repository_test.dart`:**
    *   the merge write keeps notes and ids;
    *   one Undo reverses the whole merge.
*   **`apps/mobile/test/features/home/finish_summary_sheet_test.dart`:** the row
    shows for CUJ 10 and not for CUJ 11.

#### Item 25. Documents for PR 2 (Modify)

*   **`docs/designs/workout-feedback.md`.** Add a "Revised by" note. Amend the
    Update row's trigger, and the divergence paragraph of its agent surface.
*   **`CHANGELOG.md`.** Changed: "Update on the Finish summary appears only
    when you add or remove exercises, change the number of sets, or change
    Exercise Groups, and it no longer copies your loads or reps into the saved
    workout."

### PR 3: Load leaves the rest of the Template writers

Verifies: V1, V2, V4.

#### Item 26. `apps/mobile/lib/domain/training/plan_validation.dart` and `apps/server/src/agent-validation.ts` (Modify), `packages/contract/src/agent-validation.ts` (Modify)

*   **Type / Scope**: Shared validation, Dart and TS.
*   **Proposed Changes**:
    *   Add `validatePrescriptionWrite` and `validateAgentPrescriptionWrite`
        (section 6), re-exported from the contract package.
    *   Call them from the editor save, `addPrescription`,
        `updatePrescription` and the `batchWriteAgentPlanTree` request items.
        Leave the existing validators on every stored-row path.
    *   Docstrings say why stored rows are exempt.

#### Item 27. `packages/golden-vectors/vectors/m33-plan-validation.json` (Modify)

*   **Type / Scope**: Golden vectors.
*   **Proposed Changes**: Add cases with `"check": "write"`:
    *   fixed with a load: rejected;
    *   copy-previous with a load: rejected;
    *   a `null` load: accepted;
    *   reps only: accepted;
    *   no values on a load-only exercise: accepted.

    Also add a `"check": "stored"` case where a stored load is accepted.

#### Item 28. `apps/server/src/agent-plan-tree-batch-write.ts` and `apps/server/src/agent-plan-reads.ts` (Modify)

*   **Type / Scope**: Agent operations.
*   **Proposed Changes**:
    *   Prescription `values` use the new `AgentPrescriptionValuesSchema`,
        which has an optional `load` described as not accepted. Request items
        run `validateAgentPrescriptionWrite`, and rows are written with load
        null.
    *   Remove `load` from `AgentPlanPrescription` in the read.

#### Item 29. `apps/server/src/agent-plan-capture.ts` and `apps/mobile/lib/domain/training/workout_capture.dart` (Modify)

*   **Type / Scope**: Capture, in both languages.
*   **Proposed Changes**:
    *   Strip load from each Set before `_collapseSets`, and its TS twin, merge
        adjacent Sets.
    *   Set `workoutCaptureGoldenSchemaVersion = 2`.
    *   `apps/mobile/lib/data/repositories/workout_capture_repository.dart`
        needs no change: it builds its content with `captureWorkout`, so it
        inherits the strip.

#### Item 30. `packages/golden-vectors/vectors/m33-workout-capture.json` and `.schema.json` (Modify)

*   **Type / Scope**: Golden vectors, v2.
*   **Proposed Changes**:
    *   Cases: a pyramid merging after the strip, and a load-only exercise
        captured as one block of N sets with no values.
    *   Update the version asserts in
        `packages/golden-vectors/test/vectors.test.mjs` and
        `apps/server/test/agent-plan-capture.golden.test.mjs`.

#### Item 31. `apps/server/src/agent-mcp.ts` (Modify)

*   **Type / Scope**: MCP descriptions.
*   **Proposed Changes**: These tools say Templates hold no load:
    *   `agent_batch_write_plan_tree`;
    *   `agent_get_workout_template`;
    *   `agent_list_workout_templates`;
    *   `agent_capture_workout_template`.

#### Item 32. CI path filter and contract for PR 3

*   Add `apps/server/src/agent-plan-tree-batch-write.ts` to the `golden` path
    filters in `ci.yml` and `ci-local.mjs`, since it now calls the shared
    validator.
*   Run `pnpm --filter @perennia/contract generate`.

#### Item 33. `agent-skills/perennia/SKILL.md` and `agent-skills/perennia/references/api-operations.md` (Modify)

*   **Type / Scope**: Agent guidance.
*   **Proposed Changes**:
    *   Templates hold targets, never load. Load comes from the Last Session.
    *   An agent that wants specific loads writes them onto the Workout's
        Planned Sets after materialize, with `batchWriteAgentWorkout`
        (`agent_batch_write_workout`). If performed, they become the next
        session's memory.
    *   `manage-plan-tree` rejects a non-null Prescription load with
        `prescription_load_forbidden`; `load: null` is accepted.
    *   The `materialize-workout-template`, `capture-workout-template` and
        `update-workout-template-from-workout` paragraphs match their operation
        descriptions: materialize fills load from the Last Session, capture
        strips load (a pyramid at fixed reps becomes one block), and update
        merges structure instead of replacing the Template's child content.
    *   The api-operations "Workout Template Materialize Shape" paragraph says
        the same: values from the Last Session, absent load when never
        performed. It is hand-written, outside the generated command map.

#### Item 34. Tests for PR 3

*   **`apps/mobile/test/domain/plan_validation_test.dart` and
    `apps/server/test/agent-validation.golden.test.mjs`:** the write rule.
*   **`apps/server/test/agent-plan-tree-batch-write.test.mjs`:**
    *   a 422 for a non-null load (CUJ 12);
    *   `load: null` accepted;
    *   a stored sibling load does not block a write.
*   **`apps/server/test/agent-plan-reads.test.mjs`:** there is no `load` key.
*   **`apps/mobile/test/data/workout_capture_repository_test.dart`,
    `apps/mobile/test/domain/workout_capture_golden_test.dart` and
    `apps/server/test/agent-plan-capture.golden.test.mjs`:** capture v2.
*   **`apps/mobile/test/data/template_materialize_repository_test.dart`:**
    restore an archive whose Prescription holds a load, then materialize; the
    load is ignored (CUJ 13).

#### Item 35. Documents for PR 3 (Modify)

*   **`CHANGELOG.md`.** Changed, for agents:
    *   "`batchWriteAgentPlanTree` rejects a non-null Prescription `load` with
        `prescription_load_forbidden`."
    *   "`AgentPlanPrescription.load` is removed."
*   **Release note** (not a CHANGELOG line). This release is a minor bump.
    Stored saved-workout loads are ignored, and cleared on the next save.
*   **`docs/designs/exercise-memory.md`.** Status becomes **Current**, and its
    `docs/designs/SITEMAP.md` row becomes Current too.

## Verification Plan

*   **V1. Gate.** `pnpm ci:local --changed` before each PR, and the full
    `pnpm ci:local` before opening PR 3.
    *   Jobs: `mobile`, `js`, `golden`, `contract`, and `sync`.
*   **V2. Golden vectors.** These pass in Dart and in TS:
    *   m45-exercise-memory;
    *   m34-plan-materialize;
    *   m34-plan-divergence;
    *   m33-workout-capture;
    *   m33-plan-validation.
*   **V3. Repositories against in-memory SQLite.** Items 18, 24 and 34.
*   **V4. Widget tests.**
    *   the Training Screen and the Template editor (items 18 and 34);
    *   `finish_summary_sheet_test.dart` (item 24).
*   **V5. Kill and reopen.** `exercise_memory_reopen_test.dart`, after
    materialize and after a Log set that carried a load.
*   **V6. Performance.** `materializeTemplateBudget`,
    `exerciseOpenMemoryBudget`, and the unchanged
    `setSaveConfirmationFrameBudget`.
*   **V7. Accessibility.**
    *   the "–" label;
    *   the "Enter a load" Notice announced, with focus on the load field;
    *   the editor at 2.0 text scale.
*   **V8. Contract.** `contract-drift` after each regeneration. Agent
    materialize parity uses rows matching an m45 case, in the `js` job.

*Drafted with EGM*
