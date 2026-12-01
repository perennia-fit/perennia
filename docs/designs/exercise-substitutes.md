# Exercise Substitutes

*   **Author:** Leonardo Pinheiro
*   **Status:** Draft
*   **Date:** 2026-11-30 (revised 2026-12-01 after review)

Project conventions: [AGENTS.md](../../AGENTS.md),
[CONTEXT.md](../../CONTEXT.md), [ARCHITECTURE.md](../../ARCHITECTURE.md),
[DESIGN.md](../../DESIGN.md). Builds on
[Plan-Guided Logging](plan-guided-logging.md) (Critical User Journey 13,
Replace an exercise), [Platform Library Updates](platform-library-updates.md)
and [Food Aisles](food-aisles.md), whose decision model and labeller this spec
reuses.

--------------------------------------------------------------------------------

## Overview

When a user replaces an exercise in a Workout (the *anchor*), Perennia should
suggest the few Platform Library exercises that best stand in for it: a Dumbbell Bench Press or
a Machine Chest Press for a Bench Press, never an Overhead Barbell Press. Today
**Replace exercise** opens the full exercise picker on the Workout's Focus, with
no ranking, so the user has to know the alternatives and search for them.

This spec adds a short ranked list of **Substitutes** at the top of that picker.
The list is built from a small set of attributes for every Platform Library
exercise, such as movement pattern, primary muscle and how the exercise is
measured. Clef, a decision model run locally, labels those attributes when the
library is built. The ranked lists ship with the app as a read-only file, and a
person checks the result by rating suggested swaps. The app chooses what to show
on the device, with no network. Agents get the same ranked lists, when the app
and the server are on the same library version, through a REST operation and a
Model Context Protocol (MCP) tool.

Outside sources named in this spec:

*   **wger**: the open exercise database most Platform Library exercises come
    from, under CC-BY-SA 4.0.
*   **free-exercise-db**: a public-domain (Unlicense) exercise data set the
    pilot used and this spec drops.
*   **Clef**: the decision model of Food Aisles, Apache 2.0, run by a maintainer
    at library build time.
*   **ExRx**: a commercial exercise site whose terms rule out its use.
*   **Ollama**: the local model server that runs Clef, as in Food Aisles.

## The Problem

A user mid-Workout finds the machine they planned to use taken. To swap, they
open Replace, which lists every exercise under the Workout's Focus (around 1,000
under Weights). They scroll or search by a name they have to think of
themselves. The picker cannot help, because the library records almost nothing
about what an exercise does:

*   An exercise has a name, Dimensions, one Category, Equipment and Focuses.
    There is no muscle, movement or description field. The library generator
    reads primary and secondary muscles from one of its sources and then drops
    them.
*   Category is coarse and sometimes wrong. A body-part label cannot tell a
    bench press from an overhead press, both of which work the shoulders, or a
    hip thrust from a hip abduction.
*   Names mislead. Close-Grip Bench Press differs from Bench Press by one word,
    but moves the work to the triceps and is a poor substitute. Machine Chest
    Press and Dumbbell Bench Press share few words with Bench Press and are the
    best substitutes.
*   Equipment is incomplete. 325 exercises had none at the last count, and
    machines are under-tagged.
*   The library offers many variants of the common lifts (57 names contain
    "chest press" or "bench press", 106 contain "squat"), so a useful list has
    to prefer the mainstream ones. Only a handful of exercises per Focus are
    listed as starters (`tools/platform-exercise-focus.mjs`), and usage data
    cannot fill the gap: Perennia collects no behavioral analytics.

A Workout Template has no Replace action either. That is a separate gap, a
missing action rather than a missing ranking, and is left to its own spec.

A pilot on the current library (1,436 exercises) tested whether attribute labels
can produce useful Substitutes. The method this spec adopts (soft) reached 0.93
precision, and every one of the 15 test exercises got at least three accepted
Substitutes. It also showed
what the design still has to handle: two of Lat Pulldown's top five were the
same exercise under another name, and Leg Curl's top five held two rejected
suggestions. [The pilot](#the-pilot) summarises it, since its working files are
not published; the appendices publish the parts an implementer needs.

## Goals

A list of suggestions loses the user's trust in three ways: **a wrong
suggestion**, **a duplicate** (the same exercise under another name), and **an
empty list** when good substitutes exist. The goals below address each.

*   **Suggest Substitutes on Replace.** When the user chooses **Replace
    exercise** on a Workout Exercise, the picker opens with up to five ranked
    Substitutes above the full list. Picking one replaces the exercise exactly
    as Critical User Journey (CUJ) 13 of Plan-Guided Logging does today.
*   **Few and accurate.** Show at most five, and fewer when fewer clear the
    similarity cutoff; a list of one is acceptable. Before release, an
    acceptance check (PR 1) requires, on the test exercises:
    *   precision of at least 0.90: at least 90% of the rated pairs shown are
        accepted;
    *   coverage: at least 13 of the 15 Weights test exercises have three or more
        accepted pairs among those shown;
    *   each of the four test exercises from other Focuses has at least one
        accepted Substitute.
*   **Never a rejected pair.** A pair a person rated `no` or `same` is never
    suggested, including Bench Press → Overhead Barbell Press and Bench Press →
    Close-Grip Bench Press.
*   **Similarity, scaled by mainstream standing.** Rank by how closely the
    candidate matches the exercise's movement pattern, primary muscle and
    measurement, multiplied by a mainstream factor from 0.5 to 1.5. Mainstream
    standing dominates: a confident staple above the cutoff outranks any
    confident niche candidate, and similarity orders the rest. The user's own
    history plays no part.
*   **No duplicates in a list.** A pair a person rated `same` is never suggested
    as anchor and candidate, and never appears twice in one list; it is listed as
    a merge candidate, because the lasting fix is a library merge. The build
    report also lists likely duplicates for a person to rate.
*   **Offline.** The ranked lists ship as a file beside the library seed and load
    at app start. Opening the picker makes no network call and shows no spinner.
*   **Same lists for Agents.** A REST operation and an MCP tool return the same
    ranked list the app uses, resolved against the user's catalog, when the app
    and the server are on the same library version. The app shows the first five
    not already in the Workout.
*   **Auditable labels.** The questions, the labels and the model version they
    were made with are committed, and the build is deterministic from committed
    files.
    A person corrects results by rating suggested pairs, not attribute values:
    the pilot showed a non-specialist cannot judge most attribute values, but
    can judge a suggested swap.

## Non-Goals

*   **Suggestions for User Library exercises that shadow nothing.** A
    User Library exercise that shadows no Platform Library exercise has no
    attributes, because Clef runs only at library build time and cannot run on a
    phone. Replace on such an exercise shows the picker without Substitutes, and
    it is never suggested. A User Library exercise that shadows a Platform
    Library exercise stands in for it, as anchor and as candidate (see
    [Shadowing](#shadowing)). User-tagged substitutes are a possible later
    feature.
*   **Replace in a Workout Template.** A separate spec. When it exists, it passes
    the entry's exercise to the picker as the anchor, and the Substitutes section
    works there unchanged.
*   **Substitutes on Exercise Overview.** No user need calls for it yet (see
    Future Improvements).
*   **Filtering by experience.** A correct Substitute is shown to every user.
*   **History or popularity from usage.** Mainstream status is a labelled
    attribute.
*   **Filtering by the user's Equipment.** The User Profile's Training setup is
    a draft spec. A later filter would need more than ten ids per exercise or
    the attributes on the device, so it needs a format change of its own.
*   **Dismissing a Substitute.** A user cannot hide a suggestion they cannot use
    (a machine their gym lacks). A possible later feature.
*   **Direct and good tiers.** One ranked order; see
    [Alternative H](#alternative-h-direct-and-good-tiers).
*   **Showing generated text.** Descriptions written for the labeller stay
    internal. The app shows no exercise description.
*   **Correcting Equipment, Dimensions or Category.** A separate library data
    change.
*   **ExRx data.** See [Alternative A](#alternative-a-exrx-data-scraped-or-licensed).
*   **Changing history.** A substitution is a Replace, which never edits a
    recorded Set. The lists are reference data.

## Open Questions

*   **Does the acceptance check pass?** The pilot measured an earlier
    configuration. PR 1 runs the final one, with wger text and then, if needed,
    with Haiku descriptions; if both miss a target, this spec is revised before
    PR 1 merges.

Settled during drafting and review:

*   **free-exercise-db text is dropped.** See
    [Alternative M](#alternative-m-keep-free-exercise-db-text-as-an-input).
*   **Haiku descriptions are a fallback.** Labelling starts from wger text; the
    description stage is built only if the acceptance check misses a target. See
    [Alternative T](#alternative-t-haiku-descriptions-by-default).
*   **A kept Retired Exercise has its merge target's Substitutes**; see
    [Ranking](#ranking).
*   **The model is pinned.** See [The labels](#the-labels).
*   **Recall is not a target.** Coverage replaces it; see [The pilot](#the-pilot).
*   **Quality is checked once, not in CI.** See
    [Alternative P](#alternative-p-quality-targets-in-ci).
*   **Template Replace and Exercise Overview are out of scope** (Non-Goals).

## Critical User Journeys (CUJs)

### CUJ 1: The bench is taken

*   **Given** a Workout with Bench Press planned for three Sets, and every bench
    in use,
*   **When** the user chooses **Replace exercise** on it,
*   **Then** the picker opens with "Substitutes for Bench Press" at the top,
    listing up to five exercises such as Dumbbell Bench Press and Machine Chest
    Press, and never Overhead Barbell Press or Close-Grip Bench Press; picking
    one replaces the exercise as Replace does today, with "Replaced · Undo".

### CUJ 2: Searching instead

*   **Given** the picker open with Substitutes shown,
*   **When** the user types "cable",
*   **Then** the Substitutes section disappears and the search results show as
    today; clearing the field brings the section back.

### CUJ 3: Nothing close enough

*   **Given** an exercise with no Substitute, such as an unusual mobility drill,
    or an exercise the user created that shadows no Platform Library exercise,
*   **When** the user chooses **Replace exercise**,
*   **Then** the picker opens exactly as it does today, with no Substitutes
    section and no empty-state message.

### CUJ 4: A customized exercise

*   **Given** the user customized Dumbbell Bench Press, so their User Library
    "Dumbbell Bench Press" shadows the Platform Library one,
*   **When** they replace Bench Press,
*   **Then** their own Dumbbell Bench Press appears where the Platform Library
    one would. If they later archive their copy, it no longer shadows anything,
    and the Platform Library Dumbbell Bench Press appears again.

### CUJ 5: Already in the Workout

*   **Given** a Workout that already holds Dumbbell Bench Press,
*   **When** the user replaces Bench Press,
*   **Then** Dumbbell Bench Press is not among the Substitutes, and the list
    fills to five from further down the ranking where it can.

### CUJ 6: An Agent looks for a swap

*   **Given** an Agent with an API key for a user mid-Workout,
*   **When** it calls `GET /agent/exercises/{exerciseId}/substitutes` for Bench
    Press, or the MCP tool `agent_list_exercise_substitutes`,
*   **Then** it receives up to ten exercises in the app's order. With the app and
    the server on the same library version, the first five are what the app shows
    when nothing is excluded. The operation does not exclude exercises already in
    the Workout; the Agent drops those itself.

### CUJ 7: A maintainer changes the library

*   **Given** a library change that adds 12 exercises and renames 3,
*   **When** the maintainer runs `label` and `build`,
*   **Then** the 12 new and 3 renamed exercises get labels and Substitutes, and
    the shipped file and server module change in the same pull request, with the
    build report's figures in its description.

If the maintainer skips `label`, the 3 renamed exercises keep ranking on their old
labels and are listed as stale, the 12 new ones have no Substitutes until the next
run and are listed as unlabelled, and CI still passes.

## Technical Plan (Architecture)

### Overview of the parts

| Where | Part | Change |
| :-- | :-- | :-- |
| Maintainer tools | `tools/exercise-substitutes/` (new) | `label` and `build`, with their pure functions in one module; `describe` only if needed (see [The acceptance check](#the-acceptance-check)) |
| Committed data | `tools/data/exercise-substitutes/` (new) | Labels and a person's ratings; descriptions only if needed |
| Shipped data | `apps/mobile/assets/seeds/platform_exercise_substitutes.json` (new) | Up to ten ranked Substitute ids per Platform Library exercise |
| Server seed | `tools/generate-server-platform-exercise-seed.mjs` and its generated module | Carries the lists to the server |
| Shared logic | Dart and TypeScript `selectSubstitutes`, golden vectors | Choosing what one user sees |
| App | `ExerciseRecord` and the catalog merge, the exercise catalog picker, Replace in a Workout | The Substitutes section |
| Server | Agent read surface, agent catalog store, MCP | `GET /agent/exercises/{exerciseId}/substitutes` |
| Contract | `packages/contract`, Dart client, agent skill | Regenerated |
| Docs | `CONTEXT.md`, `docs/development.md`, licence notices | The Substitute term; the rebuild steps |

```text
 maintainer machine                                     repository / CI / app / server
 ──────────────────                                     ──────────────────────────────
 seed + wger text ($WGER_REPO) ──► label ◄── Ollama + Clef (local)
                                      └──────────► attribute-labels.ndjson ──────┐
 a person, editing by hand ─────────────────────► ratings.csv ───────────────────┤ (committed)
 seed ──► build ◄────────────────────────────────────────────────────────────────┘
            ├──► platform_exercise_substitutes.json ──► app asset
            │                         └──► server seed module (generator)
            └──► build/exercise-substitutes/report.txt
 CI: formats, the model digest, the shipped file equals a fresh build, golden vectors

 only if the acceptance check needs it:
 seed + wger text ──► describe ◄── Claude Haiku (Anthropic API) ──► descriptions.ndjson ──► label
```

`label` needs the model server and a wger checkout, so it runs only on a
maintainer's machine. `build` runs anywhere and, with `--check`, in CI.

### The pilot

The pilot ran on the library as merged on main (1,436 exercises).

**Terms.** A *candidate* is a suggested replacement for an anchor; a *pair* is
one anchor and one candidate. A person rated pairs `direct`, `good`, `same` (the
same exercise under another name) or `no`. A pair is **accepted** when rated
`direct` or `good`, and **rejected** when rated `no` or `same`. **Precision** is
the share of rated shown pairs that are accepted; **coverage** counts anchors
with three or more accepted pairs among those shown. The *LLM judge* was Claude
Opus, given the person's ratings as examples.

**Labelling.** Clef, the decision model from Food Aisles, answered seven
fixed-choice questions in one request per exercise, returning a probability for
every option. Its input was the exercise's name, its seed Category, Equipment and
Dimensions, and a description: wger text where the exercise had one (528
exercises), free-exercise-db text matched by name (192), and a reference-style
entry written by Claude Haiku for every exercise (123 of them written from the
name alone). An earlier comparison on 115 exercises found:

*   Adding Haiku text to source text changed 27 of 690 answers; adding a line
    naming four reference books changed 15. The book line was dropped. Neither
    figure says whether the answers got better, so this spec starts without
    Haiku text and adds it only if
    [the acceptance check](#the-acceptance-check) shows a need.
*   Asking all questions in one request and asking one question per request
    disagreed on up to 11 of 115 answers per attribute. The pilot kept one
    request per exercise.
*   An instruction telling Haiku to assume body weight when no implement was
    stated produced confident wrong answers. The prompt in
    [Appendix B](#appendix-b-the-description-prompt) makes each entry state where
    its implement came from instead.
*   A non-specialist could not judge most attribute values, so review moved from
    labels to suggested pairs.

**Ranking.** Five methods proposed up to five candidates for 15 Weights
exercises: Barbell Squat, Bench Press, Incline Dumbbell Press, Leg Press, Pec
Deck, Leg Extension, Deadlift, Romanian Deadlift, Leg Curl, Hip Thrust, Abductor
Machine, Lat Pulldown, Bent-Over Barbell Row, Overhead Barbell Press, Triceps
Pushdown.

| Method | What it does |
| :-- | :-- |
| exact | Same answer on every attribute |
| neighbor | Same muscle with a related movement, or same movement with a related muscle |
| soft | Overlap of the two exercises' probabilities, weighted by attribute, times a mainstream factor |
| pairwise | Clef asked directly whether one exercise substitutes for the other |
| baseline | Same Category and Dimensions, ranked by shared name words; no model |

The methods showed 208 distinct pairs. The LLM judge rated all of them: the 53
the person had rated first by leave-one-anchor-out (each anchor's pairs judged
with the other anchors' ratings as examples), and the other 155 with all 53 as
examples. A **spot check** then drew 58 of the judge's ratings for the person:
every pair the judge rejected, plus three it accepted for each of the 10 anchors
the person had not rated. The person rated 12 of them. That makes 65 person
ratings in all, listed in [Appendix C](#appendix-c-the-pilots-ratings); the
person and the judge agreed on swap or not for 57 of the 65.

Scores use the person's rating where there is one and the judge's otherwise; the
figure in brackets is the number of pairs the person rated:

| Method | Shown | Precision | Precision on the person's ratings | Anchors with no candidate |
| :-- | --: | --: | --: | --: |
| exact | 54 | 0.96 | 1.00 (23) | 2 |
| neighbor | 59 | 0.85 | 1.00 (19) | 2 |
| soft | 75 | 0.93 | 1.00 (28) | 0 |
| pairwise | 72 | 0.94 | 0.96 (26) | 0 |
| baseline | 75 | 0.84 | 0.91 (22) | 0 |

Soft was the only method to give all 15 anchors three or more accepted
candidates (pairwise 14, exact 10). Of the accepted pairs any method surfaced,
soft's lists held 44%, exact's 27%; this is not recall, because no method can
surface what none found. Soft's rejected pairs were Leg Curl → Romanian Deadlift,
Leg Curl → Leg Extension, Deadlift → Barbell Squat, and two pulldowns the judge
rated `same` as Lat Pulldown.

**The similarity cutoff.** Across the 208 pairs, soft's similarity (before the
mainstream factor) had a median of 0.72 for the 180 accepted pairs and 0.48 for
the 26 `no` pairs; the 2 `same` pairs scored 0.84. A cutoff of 0.55 keeps 160 of
the 180 accepted pairs and 5 of the 26 `no` pairs. On the whole library it
leaves 195 exercises with no Substitute and 246 with fewer than three. These
figures include `unknown` in the overlap, which this spec removes; the cutoff
stays at 0.55, and the acceptance check records the new counts.

### The attributes and the question

Clef answers seven attributes in one request per exercise. Every question has an
`unknown` option. [Appendix A](#appendix-a-the-question) holds every instruction,
option id and definition, and the evidence line; this table summarises them:

| Attribute | Options | Weight |
| :-- | :-- | --: |
| `pattern` | 34 movement patterns, from horizontal press to stretch | 3 |
| `muscle` | 24 primary muscles, from the sternal pectoralis to whole body | 3 |
| `measurement` | external load and reps; body weight and reps; assisted load and reps; duration; distance and duration; completion | 2 |
| `mechanics` | compound; isolation; not a resistance movement | 1 |
| `purpose` | strength; mobility; conditioning; power | 1 |
| `laterality` | two-sided; one-sided | 1 |
| `standing` | staple; common; niche | mainstream factor |

The pilot also asked for the primary apparatus. No ranking uses it, so it is not
asked. The question hash covers Appendix A's content: changing any of it changes
the hash, so the labels file is no longer usable until `label` runs again.

The request sends this state, keys in this order:

| Key | Value |
| :-- | :-- |
| `exercise` | the exercise name |
| `seed_category` | the Category's name, or `none` |
| `seed_equipment` | Equipment ids in seed order joined with `, `, or `none` |
| `seed_dimensions` | Dimension ids in seed order joined with `, `, or `none` |
| `description` | the exercise's wger text, or its committed description when the acceptance check adds descriptions (see [The labels](#the-labels)), cut to 1,200 code points; the key is left out when there is neither |

Hashes in this spec are `shortHash`: the first 16 lowercase hex digits of the
SHA-256 of a string's UTF-8 bytes. A state is hashed as its compact JSON (no
spaces, non-ASCII characters written as themselves).

### Descriptions, if needed

`describe` exists only if the acceptance check calls for it. It writes one
reference-style entry per Platform Library exercise with Claude Haiku 5.5
(`claude-haiku-5-5`) through the Anthropic API, using the prompt and user message
in [Appendix B](#appendix-b-the-description-prompt), at temperature 0. The user
message carries the exercise's wger text where the seed row links one. Haiku has
no web search, and no other source text is given. A run over the whole library
costs under one dollar. Each committed line records the prompt hash and the
input hash it was written under; an entry is rewritten when either changes. The
descriptions are Perennia's own text, published with the seed under CC-BY-SA 4.0.

### The labels

`label` is a Node port of Food Aisles' labeller
(`apps/mobile/tool/open_food_facts_bundle/label_aisles.dart` and
`aisle_pipeline.dart`). It is a port, not a reuse, because the exercise tooling
and the CI job that runs `build` are Node. It keeps the Dart labeller's model
discovery, request shape, sequential requests, retry and timeout constants,
consecutive-failure stop, checkpoints and write-once-at-end behaviour (item 3
lists them), and stores Clef's full probabilities, which the Aisles labeller
does not.

**wger text** is the `fields.description` of the wger translation whose `pk` is
the seed row's `source_attribution.translation_pk`, read from `$WGER_REPO` at the
commit the seed records in `metadata.source_commit`, with HTML tags removed,
entities decoded and whitespace runs collapsed. When descriptions are in use, an
exercise's description replaces its wger text if the description line's prompt
hash and input hash are current; otherwise `label` falls back to the wger text and
lists the exercise in its summary.

Three notions of up to date:

*   **Usable** (for `build` and CI): the labels file's header question hash equals
    the current one. Every label in a usable file is ranked on.
*   **Stale** (reported by `build`): a usable label whose exercise has changed
    since. Each label line stores `seedHash`, the hash of the state without
    `description`; `build` compares it with the current seed fields, which needs
    no wger text.
*   **Reusable** (for `label` only): usable, the header's model digest equals the
    running model's, and the line's `inputHash` equals the hash of the exercise's
    current full state. `label` sends every exercise whose label is not reusable.

**The accepted model.** `ACCEPTED_MODEL_DIGEST` in the tools module names the
Clef build the acceptance check measured. CI fails when the labels header names
another digest, so a new model cannot slip into an unrelated pull request.
Changing the constant means running the acceptance check again and recording its
figures here.

A label run over the whole library takes about 90 minutes of GPU time, at the
pilot's 3.7 seconds per exercise.

### Ranking

`build` computes every Platform Library exercise's Substitutes from the usable
labels. For exercises *a* and *b* and attribute *k*, with Clef's probabilities as
stored (three decimal places):

```text
overlap_k(a, b)  = Σ over the options x of attribute k, except unknown,
                     of P_a,k(x) × P_b,k(x)         (a missing option counts as 0)
similarity(a, b) = (3·pattern + 3·muscle + 2·measurement
                    + mechanics + purpose + laterality) / 11      (each an overlap_k)
mainstream(b)    = P_b,standing(staple) + 0.5 × P_b,standing(common)
score(a, b)      = similarity(a, b) × (0.5 + mainstream(b))
```

For each exercise *a* with a usable label, the candidates are every other
exercise in `seed.exercises` with a usable label, except:

*   a pair (*a*, *b*) a person rated `no`, and a pair rated `same` in either
    direction (see [The ratings](#the-ratings));
*   any candidate whose similarity, rounded to six decimal places, is below
    **0.55** (the similarity cutoff; 0.55 itself is kept). See
    [The pilot](#the-pilot) for where it comes from.

The rest are sorted by score, highest first, ties broken by name and then by id,
both in code-unit order. Walking that order, a candidate is skipped when a
higher-scored candidate already taken forms a `same` pair with it, so one exercise
never appears twice under two names. The first ten taken are kept. An exercise
with no usable label has no list and appears in no list.

**Mainstream status dominates.** Similarity is at most 1, so a candidate Clef
is sure is niche scores at most 0.5, while one it is sure is a staple scores at
least 0.825 once it clears the cutoff: a confident staple outranks any confident
niche candidate, and similarity orders candidates of the same standing. That is
the pilot's soft method, unchanged.

**Merged exercises.** For each entry in the seed's `exercise_redirects`, the
merged id gets its target's list. A kept Retired Exercise (a User Library
exercise with its old Platform id) then has Substitutes with no code change.

Ten are kept so that the device can skip exercises a user has shadowed or already
added and still show five; Agents get all ten. A list is one-directional: *b* in
*a*'s list does not put *a* in *b*'s.

### The ratings

`tools/data/exercise-substitutes/ratings.csv` holds a person's ratings:
`anchor_id,anchor_name,candidate_id,candidate_name,rating`, with `rating` one of
`direct`, `good`, `same` and `no`. `direct` and `good` are kept apart only to
stay compatible with the pilot's ratings; nothing reads the difference. Names help
reviewers read the diff; `build` reads only ids. A row with an empty rating is not
yet rated and is ignored.

Ratings do two jobs:

1.  **Corrections.** A rejected pair is never a Substitute, and a `same` pair
    never appears twice in one list, as [Ranking](#ranking) says. A pair rated
    `same` is also listed in the build report as a merge candidate, settled by the
    library's merge procedure (an entry in
    `tools/data/platform-exercise-review-decisions.json`, then the generators, as
    `docs/development.md` describes).
2.  **Measurement.** The build report computes precision and coverage over the
    test exercises from these ratings.

`build` resolves every rating id through the seed's `exercise_redirects` first. A
rating whose anchor and candidate then name the same exercise, or that names an id
outside `seed.exercises`, is ignored and listed in the report.

**The test exercises** are a constant, `TEST_ANCHOR_IDS`, in the tools module: the
15 Weights exercises of the pilot, plus four from other Focuses: Pull-Up
(Calisthenics), Hip Flexor Stretch (Mobility), Rowing Machine (Endurance) and
Kettlebell Swing (Functional).

### The build report

`build` writes `build/exercise-substitutes/report.txt`, or the path given with
`--report`:

*   counts of labelled, stale and unlabelled exercises, with the ids of the stale
    and unlabelled ones;
*   per Focus, the number of exercises with no Substitute and with fewer than
    three;
*   precision and coverage over the test exercises, from each test exercise's
    first five ranked **without corrections**, so the figures measure the method,
    not the corrections. Precision is accepted ÷ rated shown pairs, printed with
    "rated *n* of *m* shown", or `n/a` when none is rated. Coverage is printed for
    the 15 Weights exercises, and accepted counts for each of the other four;
*   merge candidates: pairs rated `same`, and likely duplicates — unrated pairs
    with similarity of at least 0.80 where each is in the other's first five
    (corrected lists);
*   ignored ratings, with the reason;
*   unrated pairs among the test exercises' first fives, both without and with
    corrections, and the likely duplicates, as CSV rows with an empty rating,
    ready to paste into `ratings.csv`.

### The acceptance check

Before PR 1 merges, the final configuration is measured once on a person's
ratings, by the steps in [PR 1](#pr-1-pipeline-data-and-the-acceptance-check).
It passes when, on the test exercises:

*   precision is at least 0.90;
*   coverage is at least 13 of the 15 Weights exercises;
*   each of the four other test exercises has at least one accepted Substitute;
*   no test exercise's first five holds both members of a pair rated `same`.

**The default arm (W)** labels with wger text as the description. If it passes,
the description stage is not built. If it misses a target, `describe` is built and
run, and the library is labelled again with descriptions (arm D). Arm D is kept
only if it passes; if neither passes, this spec is revised before PR 1 merges.

The figures of each arm run, and the per-Focus counts of exercises with no
Substitute or fewer than three, are recorded in this section in PR 1, with the
model digest they were measured on.

After the check, quality is reported, not gated: each later library change shows
its figures in the build report and the pull request, as Food Aisles' builder
does with its counts.

### The shipped file

`platform_exercise_substitutes.json` is JSON with keys in code-unit order, no
spaces, and one trailing newline:

```text
{"format":"perennia-exercise-substitutes","formatVersion":1,"substitutes":{"<exercise id>":["<id>", …up to 10], …}}
```

Exercises with an empty list are left out; merged ids carry their target's list.
At up to ten ids per exercise the file is about 0.5 MB. It is bundled as a Flutter
asset and carried into the server's generated seed module. A seed changed without
a rebuild is caught by CI, which rebuilds the file and compares.

### What CI checks

From committed files only:

*   The data files parse; the labels header carries the current question hash and
    `ACCEPTED_MODEL_DIGEST`.
*   The shipped file equals a fresh `build` (`build.mjs --check`), and the server
    module equals a fresh generation. These cover every ranking rule, because the
    rules are unit-tested in the tools tests.
*   Normalized Platform Library names are unique in `seed.exercises` (see
    [Shadowing](#shadowing)).
*   The LICENSE notice and `THIRD_PARTY_DATA.md` contain the Substitutes
    paragraph.
*   The golden vectors pass in Dart and TypeScript.

CI has no quality targets; see
[Alternative P](#alternative-p-quality-targets-in-ci).

### Shadowing

A User Library exercise **shadows** a Platform Library exercise when their names
match after normalizing. Only a User Library exercise that is not archived
shadows. Each side keeps the rule it has today:

*   **The app** uses `markShadowingUserExercises` in
    `apps/mobile/lib/domain/training/exercise_catalog_merge.dart` (names trimmed
    and lowercased by `normalizeExerciseName`), which already drives the Exercise
    List. It now records which Platform Library exercise each User Library
    exercise shadows, in a new `ExerciseRecord.shadowedPlatformExerciseId`, next
    to the existing `shadowsPlatformExercise` flag.
*   **The server** uses `loadCatalogForUser` in
    `apps/server/src/agent-catalog.ts` (trimmed, lowercased, inner whitespace
    collapsed), which sets `shadowedPlatformExerciseId` on each User Library
    exercise.

CI checks that Platform Library names are unique after normalizing, so each side
links a User Library exercise to at most one Platform Library exercise. The two
rules differ only for a User Library name with doubled inner spaces; that gap
exists today and this spec leaves it.

### Choosing what to show

The shipped lists are the same for everyone. What one user sees also depends on
their own exercises, so one function decides it, in Dart for the app and in
TypeScript for the server, pinned together by golden vectors:

```text
selectSubstitutes(anchorId, lists, exercises, excludeIds = {}, limit) → ids
  exercises: the user's visible catalog — User Library exercises not archived,
             and Platform Library exercises not hidden — each
             {id, isPlatform, shadowedPlatformExerciseId (null when it shadows none)}

  shadowOf  = for e in exercises sorted by id, where e.shadowedPlatformExerciseId != null:
                set shadowOf[e.shadowedPlatformExerciseId] = e.id unless already set
                (so the lowest id wins)
  visible   = { e.id → e  for e in exercises }
  listId    = visible[anchorId]?.shadowedPlatformExerciseId ?? anchorId
  chosen    = []
  for id in lists[listId] ?? []:
      c = shadowOf[id] ?? (visible[id]?.isPlatform == true ? id : null)
      if c == null or c == anchorId or id in excludeIds or c in excludeIds
         or c in chosen: skip
      chosen.append(c)
      if len(chosen) == limit: stop
  return chosen
```

The app calls it with a limit of 5, the server with 10. Excluding by both the list
id and the mapped candidate means a Workout that holds a Platform Library
exercise is not offered the user's customized copy of it, and the other way
round. A User Library exercise that shadows nothing has no list and is never a
candidate. A kept Retired Exercise is a User Library exercise whose id is its old
Platform id: its own id is never a candidate, and it has its merge target's list
as anchor. Platform Library exercises cannot be archived; a hidden one (a Retired
Exercise, or a row the device has not received yet) is absent from `exercises`.

### Loading the lists

`PlatformExerciseSubstitutesSource` reads the asset once per app process, on the
main isolate, as `AssetPlatformExerciseSeedSource` reads the seed. A keep-alive
`FutureProvider`, `platformExerciseSubstitutesProvider`, exposes the lists, as
`focusStarterExerciseIdsProvider` exposes Focus starters, and the app root reads
it once after the first frame, so the lists are normally loaded before a
Workout's picker opens. A malformed file or an unknown `formatVersion` gives an
empty map and a `debugPrint`, which hides the feature rather than failing a
screen.

### The picker

`ExerciseCatalogPicker` gains two optional parameters: the anchor's exercise id
(`substitutesForExerciseId`) and the ids it cannot add (`excludeExerciseIds`).

*   **Inputs.** The picker builds the `SubstituteCandidate`s from its own
    non-virtual sections, the merged catalog it already holds, and takes the anchor's
    name from the same catalog. No second catalog stream is added.
*   **When the section shows.** When `platformExerciseSubstitutesProvider` had a
    value at the moment the picker opened, `selectSubstitutes` returns at least
    one exercise, and the applied (debounced, trimmed) search query is empty. The
    picker takes the lists as they were when it opened, so the section never
    appears late under the user's thumb. A picker opened before the lists loaded
    shows no section.
*   **Where.** Above the page summary (`_PageSummary`), after the filter controls,
    outside the paged slice: its rows do not count toward "Showing 1-30 of N" or
    the 30-row page. The Focus, Body part and Equipment filters do not touch it,
    since a good substitute can sit under another Focus or Category.
*   **Header.** "Substitutes for {name}", wrapped in `Semantics(header: true)`.
*   **Rows.** The picker's usual row, with its actions and its "Customized"
    caption, keyed with a `substitute` scope:
    `ExerciseCatalogPicker.substituteRowKey(id)` is
    `exercise-catalog-substitute-select-$id`, and the row's other keys take the same
    `substitute-` infix, so a Substitute that also appears further down keeps
    unique keys. Substitutes stay in their usual place in the list below.

### Replace in a Workout

`replace_exercise.dart` passes the Workout Exercise's `exerciseId` as the anchor,
and the exercise ids of the Workout's other non-deleted Workout Exercises
(`workoutExercises.listActiveForWorkout`) as the exclude set. Everything after the
pick is CUJ 13 of Plan-Guided Logging, unchanged.

### Agent surface

*   **New operation.** `GET /agent/exercises/{exerciseId}/substitutes`
    (`listAgentExerciseSubstitutes`) returns `{ "exercises": [AgentExercise, …] }`,
    at most ten, in order. The route sits in `agent-read-surface.ts` beside the
    exercise analytics route.
*   **Anchor.** Resolved with `getExerciseById`, which follows redirects. When that
    returns nothing, the store looks the id up with `getExercisesByIds({ids:
    [exerciseId], includeShadowed: true})`: a Platform Library exercise the user
    shadows resolves to the user's shadowing exercise, so a Workout Exercise added
    before the user customized it gets the same list as in the app. An id found
    neither way returns 404 with `AgentReadExerciseNotFoundResponseSchema`. An
    exercise with no Substitutes returns an empty list.
*   **MCP.** A tool `agent_list_exercise_substitutes`, registered in `agent-mcp.ts`,
    with the auth fields and `params: {exerciseId}`, as the exercise analytics tool
    takes them, returning the same body; a missing anchor returns the same
    `errorResult` the analytics tool returns. Its description: "Up to ten
    exercises from the user's catalog suggested in place of this one, best first,
    as the app ranks them."
*   **Contract diff.** `openapi.json` gains the path, its params schema and its
    response schema; the TypeScript and Dart clients and the command map gain the
    operation. No existing schema changes.
*   **Replace by an Agent** is unchanged: an Agent rewrites a Workout's Sets
    through `batchWriteAgentWorkout`, and now has a ranked list to choose from. It
    leaves out exercises already in the Workout itself.
*   **Version skew.** The app's lists come with its release and the server's with
    its deployment. They match when both are on the same library version; until
    then they can differ (see [Risks](#risks)).

### Invariants

*   **Derived values are never stored or synced; this spec makes one scoped
    exception.** The rule keeps analytics over user data from going stale. The
    Substitute lists are derived only from reference data, never from anything a
    user logged, and are rebuilt with the library itself. They ship as a read-only
    asset, never enter the user's database, sync, backups or the portable archive,
    and CI fails if they differ from a fresh build.
*   **Sets are self-describing.** A Replace is CUJ 13 and edits no performed Set.
*   **Delete is archive.** An archived User Library exercise is not suggested.
    Nothing is deleted.
*   **Local writes never block on the network.** The lists are local.
*   **No behavioral analytics.** Ranking reads no usage data, local or remote.

### Vocabulary

*   **Substitute** (new term), for CONTEXT.md: "An exercise suggested in place of
    another because it has a similar movement pattern and primary muscle and is
    measured the same way. The same for every user; a User Library exercise that
    shadows a Platform Library exercise stands in for it. Distinct from Replace,
    the action that swaps an exercise in a Workout for any exercise, Substitute or
    not."
*   The attributes are pipeline-internal and are not CONTEXT.md terms. Code names
    them `ExerciseAttribute`; the word "focus" is not used for them, because Focus
    is a training discipline.

### Validation and analytics

No validation rule or analytics computation changes. One new golden-vector file
covers `selectSubstitutes`.

## Alternatives Considered

### Alternative A: ExRx data, scraped or licensed

*   **Pros**: About 2,100 exercises with target muscle, apparatus, mechanics,
    force and laterality, chosen by specialists.
*   **Cons**: ExRx's terms prohibit scraping and manual copying, explicitly
    including use to train AI models, and claim its selection and organization
    of exercises as a proprietary compilation. Its commercial API's terms were not
    reviewed; a licence restricting redistribution conflicts with a public
    repository, a CC-BY-SA seed and the agent API.
*   **Reason for Rejection**: The terms rule it out. Nothing from ExRx enters the
    pipeline, including through web search.

### Alternative B: Exact match on every attribute

*   **Pros**: Simple to state and explain; the pilot's most precise method (0.96).
*   **Cons**: One wrong answer on any of six attributes removes a good candidate.
    Leg Extension and Deadlift got none, and only 10 of 15 anchors got three. Its
    lists held 27% of the accepted pairs any method surfaced, against soft's 44%.
*   **Reason for Rejection**: Too often empty, which is the third trust failure in
    the [Goals](#goals).

### Alternative C: Hand-made neighbor tables

*   **Pros**: Lets related movements (bench and incline press) and related muscles
    (quadriceps and glutes) match without an exact answer.
*   **Cons**: The tables are hand-maintained. They paired Leg Curl with hip hinges,
    found nothing for Abductor Machine, and reached 0.85 precision.
*   **Reason for Rejection**: Soft gets the same effect from Clef's own
    probabilities, with no tables to maintain, and scored better.

### Alternative D: Ask Clef about each pair

*   **Pros**: Judges the pair directly, so it can weigh things no attribute
    captures. As precise as soft in the pilot (0.94 against 0.93).
*   **Cons**: About two million pairs for the whole library. Even limited to soft's
    top 20 per exercise, about 29,000 requests, 20 times a full label run. Its
    option text used Bench Press as the example, so the pilot could not test it
    fairly there. It got three accepted candidates for 14 of 15 anchors against
    soft's 15. The same cost rules out using it only as a "same exercise?" veto
    over each top ten (about 14,000 requests).
*   **Reason for Rejection**: No measured gain over soft, at many times the cost. A
    re-ranking step on soft's shortlist remains possible if soft's order proves
    the weak point.

### Alternative E: Name words, Category and Dimensions only

*   **Pros**: No model at all.
*   **Cons**: Names mislead in both directions (Close-Grip Bench Press against
    Machine Chest Press), and Category is wrong in places: it suggested Bench Press
    for Overhead Barbell Press, because the seed files Overhead Barbell Press under
    Chest. Precision 0.84.
*   **Reason for Rejection**: It makes the wrong suggestion the Goals rule out by
    name, and kept as the pilot's baseline it showed how much the labels add.

### Alternative F: Ship the attributes and rank on the device

*   **Pros**: Needs no exception to "derived values are never stored or synced".
    Makes a later per-user ranking, such as an Equipment filter, a device change.
*   **Cons**: The scoring would exist in Dart and TypeScript and need golden
    vectors over probability arithmetic. The probabilities are about three times
    the size of the lists. The device would score about 1,400 candidates for an
    answer that is the same for every user.
*   **Reason for Rejection**: No current feature needs per-user ranking. The rule
    keeps analytics over user data from going stale; lists rebuilt with the
    library cannot go stale, and CI checks that (see [Invariants](#invariants)).

### Alternative G: Store the lists in the app database

*   **Pros**: The lists would be queryable and reactive like other data.
*   **Cons**: A schema change, rows for the Platform Library Updates step to write
    on launch, and rows to keep out of sync, backups and the portable archive. The
    lists never change while the app runs.
*   **Reason for Rejection**: A read-only asset needs none of that.

### Alternative H: Direct and good tiers

*   **Pros**: Tells the user which suggestions are the closest stand-ins.
*   **Cons**: Soft gives one score, and nothing in the labels separates the tiers:
    three pairs the person rated `direct` have a different primary muscle in
    Clef's labels. In the spot check the person and the judge agreed on the tier
    for 4 of 10 pairs both accepted, and the person calls a changed angle or a
    one-arm version `direct` where the judge says `good`.
*   **Reason for Rejection**: There is no reliable signal to draw the line with.
    The order already puts the closest first.

### Alternative I: Spread suggestions across implements

*   **Pros**: When a machine is busy, the list offers other implements instead of
    five versions of the same machine. The pilot's exact and neighbor methods did
    this.
*   **Cons**: It overrides the similarity order, and the busy machine is already
    skipped, since it is the exercise being replaced. Soft, which did not spread,
    scored best.
*   **Reason for Rejection**: No evidence it helps. The apparatus question existed
    only to support it, so dropping both saves a question per exercise.

### Alternative J: A person reviews attribute values

*   **Pros**: Catches wrong labels at the source, before they shape any list.
*   **Cons**: A non-specialist could not judge most values (pattern, muscle)
    without looking each exercise up, while the same person could judge a pair at
    a glance. A queue chosen by low confidence also stopped working once generated
    text was an input, because generated text raised confidence on some wrong
    answers.
*   **Reason for Rejection**: Rating pairs checks what the user sees, in a form a
    non-specialist can judge.

### Alternative K: The LLM judge's ratings as the measure

*   **Pros**: Fills the pairs the person did not rate.
*   **Cons**: The judge agreed with the person on swap or not in 57 of 65 pairs, and
    both spot-check disagreements were the judge rejecting a pair the person
    accepted. A measure built on the judge's ratings would measure agreement with
    a model.
*   **Reason for Rejection**: The acceptance check measures what a person accepts.
    The judge stays a pilot tool.

### Alternative L: Similarity of description text

*   **Pros**: One embedding per exercise; no questions to design.
*   **Cons**: Not tried in the pilot. Descriptions of Close-Grip Bench Press and
    Bench Press read almost alike, which is the Close-Grip case in
    [The Problem](#the-problem). A wrong suggestion would have no attribute to
    point at, so neither a rating nor a relabel explains it.
*   **Reason for Rejection**: Untested, and harder to correct than labels.

### Alternative M: Keep free-exercise-db text as an input

*   **Pros**: Instructions for 192 exercises written by people, and structured
    muscle and equipment fields.
*   **Cons**: The Unlicense grants only the rights its authors held, and the text's
    original source is untraced; some reads like a commercial exercise site. In
    the pilot, source text changed few answers once a Haiku entry was present.
*   **Reason for Rejection**: An unresolved provenance risk for a small gain. wger
    text, already the seed's source under CC-BY-SA, stays.

### Alternative N: Haiku with web search

*   **Pros**: Better descriptions for opaque names, such as "Legend Incline Bench
    Press".
*   **Cons**: Search can return ExRx and other copyrighted text even with exrx.net
    blocked, and that text could reach a public CC-BY-SA file. About $20 to $40 per
    full run against under one dollar without. Not tested in the pilot.
*   **Reason for Rejection**: A copyright risk for an unmeasured gain. Opaque names
    get an entry that says it was inferred from the name.

### Alternative O: Write the lists into the library seed

*   **Pros**: Reuses the path Focus starter lists take (written into
    `platform_exercises.json` by `tools/platform-exercise-focus.mjs`, parsed by the
    seed loader, carried to the server by the existing generator), with no new
    asset.
*   **Cons**: `build` reads the seed. Writing its output into the same file makes
    the "equals a fresh build" check compare a file with itself, and every
    relabel rewrites the seed and its Platform Library Updates comparison.
*   **Reason for Rejection**: A separate asset keeps input and output apart. Loading
    it at app start removes the cost the reviewers saw in a second file.

### Alternative P: Quality targets in CI

*   **Pros**: A library change that lowers precision or coverage cannot merge
    unnoticed.
*   **Cons**: The figures move only when a maintainer runs `label` on their own
    machine, so the gate mostly checks the maintainer against themselves. To be
    sound it must fail on any unrated pair among the test exercises' first fives,
    so every library data pull request would wait for a person to rate pairs. Food
    Aisles, using the same model, rejected a person-labelled set gated in CI for
    the same reason (its Alternative S). A weak Substitute costs little: the full
    list is right below it.
*   **Reason for Rejection**: One acceptance check on the shipped configuration,
    then figures in each build report.

### Alternative Q: Use Workout.cool's muscle fields

*   **Pros**: The library generator already reads primary and secondary muscles from
    Workout.cool, so a muscle hint exists for many exercises at no cost.
*   **Cons**: The seed metadata records that Workout.cool's exercise-data provenance
    is undeclared upstream; only names and structured attributes are imported, and
    the muscle fields are dropped.
*   **Reason for Rejection**: The same provenance doubt as Alternative M.

### Alternative R: No Substitutes for kept Retired Exercises

*   **Pros**: A kept Retired Exercise is a User Library exercise, so treating it like
    any other needs no rule.
*   **Cons**: The user logged it, so it is the exercise they will replace. Searching
    for its merge target does not help, because the section hides while a query is
    entered.
*   **Reason for Rejection**: `build` gives each merged id its target's list from
    `exercise_redirects`, which costs nothing on either side.

### Alternative S: An exclude parameter on the agent operation

*   **Pros**: An Agent could get exactly what the app shows mid-Workout.
*   **Cons**: A new parameter and its validation, and it would still need the
    Workout's contents, which the Agent already reads.
*   **Reason for Rejection**: Returning all ten lets an Agent drop what is already
    in its Workout without losing candidates.

### Alternative T: Haiku descriptions by default

*   **Pros**: Every exercise, including the 900 with no wger text, would reach Clef
    with a description; the pilot used one for every exercise.
*   **Cons**: An Anthropic API key, a root dependency, 1,436 committed texts with
    their hashes, a licence paragraph, and a second labelling run to compare
    against. The pilot showed the text changed some answers, not that it improved
    Substitutes.
*   **Reason for Rejection**: Start without it and add it only if the acceptance
    check misses a target (see [The acceptance check](#the-acceptance-check)).

--------------------------------------------------------------------------------

## Non-Functional Requirements

### Performance

The Substitute file (about 0.5 MB) is parsed once per app process, at start, on
the main isolate, as the seed is; V8 records the parse time on a low-end Android
device. Building the section runs `selectSubstitutes`, one pass over the catalog
the picker already holds plus at most ten list ids. The full list below the
section renders as today.

### App size and cost

About 0.5 MB uncompressed; JSON of ids compresses well in the bundle. `label`
takes about 90 minutes of GPU time for the whole library and seconds for a few
exercises; `build` takes seconds. If descriptions are needed, `describe` costs
under one dollar in API fees.

### Privacy

The maintainer tools send only library data (exercise names, seed fields and wger
text) to Clef, which runs locally under Ollama, and, only if descriptions are
needed, to the Anthropic API. No user
data leaves the device for this feature. The agent operation reads the user's
synced exercises as other catalog reads do.

### Accessibility

The section header "Substitutes for {name}" is a semantic heading
(`Semantics(header: true)`). Its rows are the picker's existing rows: 48 dp touch targets, labelled, and readable at 200% text
scale. Nothing is conveyed by color.

### Rollout and rollback

The file ships with an app release. Rolling back means shipping an older file or
an empty `substitutes` object, which hides every section, with no migration.

### Risks

| Risk | Mitigation |
| :-- | :-- |
| Clef is withdrawn or changed | Labels are committed, so builds never need the model. `ACCEPTED_MODEL_DIGEST` makes CI fail on labels from another model until the acceptance check is run again on it |
| Relabelling depends on one maintainer's GPU | `build` ranks on stale labels, so a library change without a GPU run keeps working; new exercises wait for the next run (CUJ 7) |
| Labels drift after a relabel | The build report shows precision and coverage on every run, and the pull request carries them |
| App and server on different library versions | The lists can differ until both update. The Agent reads the server's list; the app shows its own. Accepted |
| Duplicates under different names | A pair rated `same` never appears twice in one list; the report lists likely duplicates for a person to rate, and the acceptance check requires them rated in the test exercises' lists |
| The asset fails to load | An empty map hides the section; the picker works as today |
| Poor or missing wger text steers a label | Wrong pairs are corrected by ratings; if the acceptance check fails, Haiku descriptions are the fallback |
| The test set is small and was used to choose the method | 19 exercises, four outside Weights, measured once on the final configuration with the cutoff held at 0.55; later figures are reported, not gated |

## Future Improvements

*   **Exercise Overview.** A Substitutes section on an exercise's Overview, once a
    browsing need is shown.
*   **Replace in a Workout Template.** Its own spec; it passes an anchor to the
    picker and gets the section unchanged.
*   **User-tagged or dismissed Substitutes**, kept per user.
*   **An Equipment filter**, with the format change it needs.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

Paths are from the repository root. Each pull request targets `main` and starts
after the one before it merges. Golden-vector id m45 is the next free one at the
time of writing.

### PR 1: Pipeline, data and the acceptance check

Covers Verification Plan items V1, V2, V3 and V7. No user-visible change, so no
CHANGELOG line.

Steps, in order:

1.  Write items 1, 3, 4, 10, 11, 12, 14, 15 and 16.
2.  Write `ratings.csv` (item 7) from [Appendix C](#appendix-c-the-pilots-ratings)
    and the two added `no` rows.
3.  On the maintainer's machine, with `WGER_REPO` checked out at
    `seed.metadata.source_commit`, run `label` (about 90 minutes of GPU time,
    started only after the maintainer who owns the GPU agrees), then `build`.
4.  A person rates every unrated pair and likely duplicate the report lists,
    adding rows to `ratings.csv`. Run `build` again.
5.  Check the targets of [the acceptance check](#the-acceptance-check). If they
    pass, go to step 7.
6.  **Contingency, only if step 5 failed.** Write items 2, 5 and 13; run
    `describe`; run `label --descriptions --out build/exercise-substitutes/arm-d.ndjson`;
    run `build --labels build/exercise-substitutes/arm-d.ndjson --report
    build/exercise-substitutes/report-d.txt`; repeat step 4 for its new pairs; check
    the targets again. If arm D passes, move its labels to item 6's path. If it
    fails, stop: this spec is revised before PR 1 merges.
7.  Commit the labels, the ratings and the shipped file; set
    `ACCEPTED_MODEL_DIGEST` to the labels header's digest; record the figures in
    [The acceptance check](#the-acceptance-check) (item 17).

#### 1. `tools/exercise-substitutes/lib.mjs` (Create)

*   **Type / Scope**: Node ES module, pure functions, no I/O.
*   **Proposed Changes**:
    *   `ATTRIBUTE_QUESTIONS`, `EVIDENCE_LINE`: [Appendix A](#appendix-a-the-question),
        exactly. `buildQuestions()` returns the request's `questions` object:
        `{<attribute>: {type: "choice", instructions: <instruction> + " " +
        EVIDENCE_LINE, criteria: {<option>: <definition>, …, unknown: null}}}`, in
        Appendix A's order, as `aisleModelRequest` builds it in Dart.
    *   `ATTRIBUTE_WEIGHTS = {pattern: 3, muscle: 3, measurement: 2, mechanics: 1,
        purpose: 1, laterality: 1}`, `SIMILARITY_CUTOFF = 0.55`, `KEEP = 10`,
        `ACCEPTED_MODEL_DIGEST` (set in step 7).
    *   `TEST_ANCHOR_IDS`: the 19 test exercises of [The ratings](#the-ratings), by
        id, with names in comments; `WEIGHTS_TEST_ANCHOR_IDS`: the first 15.
    *   `shortHash(string)`: the first 16 lowercase hex digits of the SHA-256 of
        the string's UTF-8 bytes. Unlike Dart's `_shortHash`, it hashes the string
        as given and does not JSON-encode it first. `questionHash()` is
        `shortHash` of the compact JSON of `buildQuestions()`.
    *   `wgerText(translations, translationPk)`: as
        [The labels](#the-labels) defines it, decoding named, decimal and hex
        entities; `null` when empty.
    *   `labelState(exercise, categoryName, description)`: the state table of
        [The attributes and the question](#the-attributes-and-the-question), with
        `description` cut to 1,200 code points; `seedState(...)`: the same without
        `description`.
    *   `similarity(a, b)`, `mainstream(b)`, `score(a, b)` over label answers, as
        in [Ranking](#ranking), with `unknown` left out of every overlap and a
        missing option counted as 0.
    *   `rankSubstitutes(seedExercises, labels, ratings, redirects,
        {applyCorrections})` → `Map<id, id[]>`: the ranking rule exactly,
        including the `same`-pair rule within a list and the redirect lists.
        Ratings are resolved through `redirects` first. `applyCorrections: false`
        is used only by the report.
    *   `buildReport(...)` → the text of [The build report](#the-build-report).
    *   `serializeSubstitutes(map)` → the bytes of
        [The shipped file](#the-shipped-file).
    *   Parsers `parseLabels`, `parseRatings` (and `parseDescriptions` if the
        contingency runs), which throw an `Error` naming the 1-based line and the
        problem: wrong header `format` or `formatVersion`, missing or extra keys,
        an unknown attribute, option or rating, a probability outside 0 to 1, a
        repeated id or pair. An empty rating is allowed.

#### 2. `tools/exercise-substitutes/describe.mjs` (Create, contingency only)

*   **Type / Scope**: Node CLI, run by a maintainer.
*   **Proposed Changes**: `node tools/exercise-substitutes/describe.mjs`.
    *   `lib.mjs` gains `DESCRIBE_PROMPT`, `promptHash()` and
        `describeInput(exercise, categoryName, wgerText)` from
        [Appendix B](#appendix-b-the-description-prompt), exactly.
    *   Reads the seed and `$WGER_REPO/wger/exercises/fixtures/translations.json`.
        `WGER_REPO` unset → exit 66. `git -C $WGER_REPO rev-parse HEAD` different
        from `seed.metadata.source_commit` → exit 65, naming both commits. Missing
        `ANTHROPIC_API_KEY` → exit 69.
    *   For each exercise in `seed.exercises` whose line is missing, or whose
        `promptHash` or `inputHash` differs from the current one, calls
        `claude-haiku-5-5` through `@anthropic-ai/sdk` (`messages.create`,
        `max_tokens` 1024, temperature 0, `DESCRIBE_PROMPT` as `system`,
        `describeInput(...)` as the one user message), four requests at a time.
    *   The reply must contain the eleven labelled lines of Appendix B in order,
        each at the start of a line; otherwise it is retried once, then the
        exercise is reported and skipped, keeping any old line (which keeps its own
        hashes, so `label` falls back to wger text for it).
    *   Writes `descriptions.ndjson` once at the end through a temporary file and
        rename, for `seed.exercises` only. Exits 1 when any exercise was skipped.
        No checkpoint: a stopped run costs cents to repeat.

#### 3. `tools/exercise-substitutes/label.mjs` (Create)

*   **Type / Scope**: Node CLI, run by a maintainer; a port of
    `apps/mobile/tool/open_food_facts_bundle/label_aisles.dart`.
*   **Proposed Changes**: `node tools/exercise-substitutes/label.mjs --ollama <url>
    [--model clef] [--descriptions] [--out <path>]`.
    *   **Inputs.** The seed, and wger text from `$WGER_REPO` (unset → exit 66;
        HEAD different from `seed.metadata.source_commit` → exit 65). With
        `--descriptions`, also `descriptions.ndjson`: an exercise uses its
        description when the line's `promptHash` and `inputHash` are current, and
        otherwise its wger text, listed in the summary.
    *   **Finds the model** through `GET <url>/api/tags`, matching as
        `matchOllamaModel` does, and takes the entry's `name` and `digest`; absent
        or unreachable → exit 69.
    *   **Sends** each exercise in `seed.exercises` whose label is not reusable, in
        id order, one request at a time: `POST <url>/v1/systemone` with
        `{"model": <name>, "state": labelState(...), "questions": buildQuestions()}`.
    *   **Reads** `answers.<attribute>.probabilities` for all seven attributes. An
        answer missing an attribute, or naming an option not in Appendix A or
        `unknown`, counts as a failed attempt. Probabilities are rounded to three
        decimal places, and options below 0.0005 are left out.
    *   **Failures**, as the Dart labeller: 3 attempts per exercise, 5 seconds
        apart, 300-second timeout; a 404 on the first request exits 69. An exercise
        that fails every attempt keeps its old label, or stays unlabelled, and is
        listed. After 10 exercises in a row fail, the run stops early: it merges
        what it has, writes the labels file, deletes the checkpoint and exits 1. A
        run that finishes with any exercise failed also exits 1.
    *   **Output.** `tools/data/exercise-substitutes/attribute-labels.ndjson`, or
        `--out`. Reusable labels are read from that same output file. The
        checkpoint is `<output path>.checkpoint`, written every 500 exercises in the
        labels file's format and reused by the next run. The output is written once
        at the end, through a temporary file and rename, for `seed.exercises` only.

#### 4. `tools/exercise-substitutes/build.mjs` (Create)

*   **Type / Scope**: Node CLI; run by a maintainer and, with `--check`, by CI.
*   **Proposed Changes**: `node tools/exercise-substitutes/build.mjs [--labels
    <path>] [--report <path>] [--check]`. Reads the seed, the labels and the
    ratings. Writes `apps/mobile/assets/seeds/platform_exercise_substitutes.json`
    with `serializeSubstitutes(rankSubstitutes(..., {applyCorrections: true}))`,
    and the report. `--check` writes nothing and exits 1 when the shipped file
    differs from what it would write, or when the labels header's digest is not
    `ACCEPTED_MODEL_DIGEST`.

#### 5. `tools/data/exercise-substitutes/descriptions.ndjson` (Create, contingency only)

*   **Proposed Changes**: Header
    `{"format":"perennia-exercise-descriptions","formatVersion":1,"model":"claude-haiku-5-5"}`,
    then one line per exercise sorted by id: `id`, `promptHash`, `inputHash`,
    `text`.

#### 6. `tools/data/exercise-substitutes/attribute-labels.ndjson` (Create)

*   **Proposed Changes**: Header
    `{"format":"perennia-exercise-attribute-labels","formatVersion":1,"questionHash":…,"model":…,"modelDigest":…}`,
    then one line per exercise sorted by id: `id`, `seedHash` (of `seedState`),
    `inputHash` (of `labelState`), `answers` (attribute → option → probability).

#### 7. `tools/data/exercise-substitutes/ratings.csv` (Create)

*   **Type / Scope**: Committed data, edited by hand.
*   **Proposed Changes**: RFC 4180 CSV with header
    `anchor_id,anchor_name,candidate_id,candidate_name,rating`, sorted by anchor
    name, then candidate name, in code-unit order. Content: Appendix C, the two
    added `no` rows (Bench Press → Overhead Barbell Press, and Bench Press →
    Close-Grip Bench Press), and the acceptance-check ratings. Appendix C names are
    resolved to ids by exact name in `seed.exercises`; a name that matches no
    exercise, or more than one, is resolved by hand and noted in the pull request.

#### 8. `apps/mobile/assets/seeds/platform_exercise_substitutes.json` (Create)

*   **Proposed Changes**: Written by `build`.

#### 9. `apps/mobile/pubspec.yaml` (Modify)

*   **Proposed Changes**: Add `assets/seeds/platform_exercise_substitutes.json`
    after `platform_exercises.LICENSE.md`.

#### 10. `tools/generate-server-platform-exercise-seed.mjs` and `apps/server/src/data/platform-exercise-seed.generated.ts` (Modify)

*   **Proposed Changes**: The generator also reads
    `apps/mobile/assets/seeds/platform_exercise_substitutes.json` and emits
    `export const PLATFORM_EXERCISE_SEED_SUBSTITUTES: Readonly<Record<string,
    readonly string[]>>`. The header comment names the second source. `--check`
    covers it.

#### 11. `apps/server/test/exercise-substitutes-data.test.mjs` (Create)

*   **Type / Scope**: Node test, run by the `js` job through the server's
    `test/*.test.mjs` glob, as `platform-exercise-cleanup.test.mjs` is.
*   **Proposed Changes**: The data files parse; the labels header has the current
    `questionHash()` and `ACCEPTED_MODEL_DIGEST`; normalized names in
    `seed.exercises` are unique (trimmed, lowercased, inner whitespace collapsed,
    as the server normalizes); the LICENSE notice and `THIRD_PARTY_DATA.md` contain
    the Substitutes paragraph. The shipped file's equality with a fresh build is
    `build.mjs --check` (item 14), not repeated here.

#### 12. `apps/server/test/exercise-substitutes-lib.test.mjs` (Create)

*   **Type / Scope**: Node unit tests, run by the `js` job.
*   **Proposed Changes**: Hand-made libraries of three to six exercises covering:
    the overlap arithmetic; `unknown` left out; the cutoff at exactly 0.55 (kept)
    after rounding; ties by name then id; the limit of ten; a `no` pair removed in
    one direction and a `same` pair in both; a `same` pair where both appear in a
    third exercise's list, keeping only the higher-scored; a stale label still
    ranked and reported; an exercise with no usable label in no list; a merged id
    given its target's list; a rating resolved through a redirect; a rating that
    resolves to a self-pair ignored; the precision denominator with unrated pairs;
    each parser's rejections; `wgerText`'s HTML and entity handling; `shortHash`
    of a fixed state; `serializeSubstitutes`' bytes.

#### 13. `package.json`, `pnpm-lock.yaml` (Modify, contingency only)

*   **Proposed Changes**: `@anthropic-ai/sdk` as a root devDependency, pinned to an
    exact version released at least two weeks before the pull request. Only
    `describe.mjs` imports it.

#### 14. `.github/workflows/ci.yml` and `tools/ci-local.mjs` (Modify)

*   **Proposed Changes**:
    *   The `js` and `contract` path filters gain `tools/exercise-substitutes/**`,
        `tools/data/exercise-substitutes/**`,
        `apps/mobile/assets/seeds/platform_exercise_substitutes.json`, and (for
        `js`) `apps/mobile/assets/seeds/platform_exercises.json`.
    *   The `contract-drift` job (ci-local `contract`) runs
        `node tools/exercise-substitutes/build.mjs --check` after the server seed
        check.
    *   `ci-local.mjs` mirrors each change.

#### 15. `tools/generate-wger-platform-exercises.mjs`, `apps/mobile/assets/seeds/platform_exercises.LICENSE.md` and `THIRD_PARTY_DATA.md` (Modify)

*   **Proposed Changes**: `buildDataLicenseNotice` gains a paragraph naming
    `platform_exercise_substitutes.json` and `attribute-labels.ndjson` (and
    `descriptions.ndjson` if the contingency runs) as part of the CC-BY-SA 4.0
    library data, derived from the library and wger text, with labels by Clef
    (Apache 2.0, run locally) and any descriptions by Claude Haiku. The same
    paragraph is added by hand to the LICENSE file and to `THIRD_PARTY_DATA.md`;
    the generator is not run, because a full run rewrites the seed.

#### 16. `docs/development.md` (Modify)

*   **Proposed Changes**: A "Rebuilding exercise Substitutes" section: run it after
    any Platform Library change; `label` then `build`; `WGER_REPO` at the seed's
    commit; the GPU cost; reading the build report and pasting its unrated pairs
    into `ratings.csv` for a person to rate; that a library merge needs no ratings
    edit, because ratings resolve through redirects; and that a new Clef build
    means re-running the acceptance check and updating `ACCEPTED_MODEL_DIGEST`.

#### 17. `CONTEXT.md`, this spec and `docs/designs/SITEMAP.md` (Modify)

*   **Proposed Changes**: CONTEXT.md gains the Substitute entry of
    [Vocabulary](#vocabulary), after Retired Exercise. This spec records the
    acceptance check's figures and, if the contingency ran, the arm D figures. The
    Status is left as it is.

### PR 2: Selection and Agent surface

Covers V1, V4 and V5.

#### 18. `apps/mobile/lib/domain/training/exercise_substitutes.dart` (Create)

*   **Type / Scope**: Dart domain, pure.
*   **Proposed Changes**: `SubstituteCandidate(id, isPlatform,
    shadowedPlatformExerciseId)` and `List<String> selectSubstitutes({required
    String anchorId, required Map<String, List<String>> lists, required
    List<SubstituteCandidate> exercises, Set<String> excludeIds = const {},
    required int limit})`, exactly the pseudocode in
    [Choosing what to show](#choosing-what-to-show). A docstring says why the lists
    are reference data and not stored analytics.

#### 19. `apps/server/src/exercise-substitutes.ts` (Create)

*   **Type / Scope**: TypeScript, pure.
*   **Proposed Changes**: `selectSubstitutes({anchorId, lists, exercises,
    excludeIds, limit})`, the same rule, with the same types.

#### 20. `apps/server/src/agent-read-surface.ts` and `apps/server/src/agent-catalog.ts` (Modify)

*   **Proposed Changes**:
    *   In `agent-read-surface.ts`, beside `agentExerciseAnalyticsRoute`:
        `AgentExerciseSubstitutesParamsSchema` (`{exerciseId}`),
        `AgentExerciseSubstitutesResponseSchema` (`{exercises: AgentExercise[]}`,
        at most 10), and `agentExerciseSubstitutesRoute`: `GET
        /agent/exercises/{exerciseId}/substitutes`, operationId
        `listAgentExerciseSubstitutes`, tag "Agent Catalog", responses 200, 401,
        404 (`AgentReadExerciseNotFoundResponseSchema`), 429 and 503 as on
        `agentExerciseListRoute`. Defining it there avoids an import cycle, since
        `agent-read-surface.ts` already imports `agent-catalog.ts`.
    *   In `agent-catalog.ts`: `AgentCatalogStore.listExerciseSubstitutes({userId,
        exerciseId})` → `AgentExercise[] | null`, implemented in
        `createInMemoryAgentCatalogStore` and delegated to by
        `createDrizzleAgentCatalogStore`, as `listExercises` is. It resolves the
        anchor as [Agent surface](#agent-surface) says (`getExerciseById`, then
        `getExercisesByIds({ids: [exerciseId], includeShadowed: true})` mapped to
        the shadowing exercise; neither → `null`); builds `SubstituteCandidate`s
        from the caller's visible catalog (`library === "platform"` for
        `isPlatform`, and each exercise's `shadowedPlatformExerciseId`); calls
        `selectSubstitutes` with an empty exclude set and limit 10; and maps ids
        back to `AgentExercise`.
    *   `createInMemoryAgentCatalogStore` gains an optional `substituteLists`
        argument, defaulting to `PLATFORM_EXERCISE_SEED_SUBSTITUTES`; the Drizzle
        store passes the default. Tests pass hand-made lists.

#### 21. `apps/server/src/app.ts` and `apps/server/src/index.ts` (Modify)

*   **Proposed Changes**: `app.ts` registers the route beside
    `agentExerciseAnalyticsRoute`, with the same auth and rate limit; `null` from
    the store becomes 404. `index.ts` exports the route, the two schemas and the
    function module.

#### 22. `apps/server/src/agent-mcp.ts` (Modify)

*   **Proposed Changes**: `AgentMcpExerciseSubstitutesInputSchema` (the auth fields
    plus `params: AgentExerciseSubstitutesParamsSchema`) and the tool
    `agent_list_exercise_substitutes`, registered beside
    `agent_get_exercise_analytics` with `title` "List Agent Exercise Substitutes",
    the description in [Agent surface](#agent-surface), and
    `outputSchema: AgentExerciseSubstitutesResponseSchema`. It calls the same store
    method; `null` returns the analytics tool's not-found `errorResult`.

#### 23. `packages/golden-vectors/vectors/m45-exercise-substitutes.json`, `.schema.json` and `vectors/README.md` (Create, Modify)

*   **Proposed Changes**: Top level `name`, `domain: "exercise-substitutes"`,
    `schemaVersion: 1`, `schema`, `cases`. Each case has `name`, `note`,
    `function: "select_substitutes"`, `input` and `expected`, in this shape:

    ```json
    {"name": "shadowed candidate", "note": "…", "function": "select_substitutes",
     "input": {"anchorId": "p1", "lists": {"p1": ["p2", "p3"]},
               "exercises": [{"id": "p1", "isPlatform": true, "shadowedPlatformExerciseId": null},
                             {"id": "u2", "isPlatform": false, "shadowedPlatformExerciseId": "p2"},
                             {"id": "p3", "isPlatform": true, "shadowedPlatformExerciseId": null}],
               "excludeIds": [], "limit": 5},
     "expected": ["u2", "p3"]}
    ```

    Cases: no list; a full list; a shadowed candidate replaced by the user's
    exercise; a shadowing anchor using its Platform list; two User Library
    exercises shadowing one Platform id (the lowest id wins); a hidden Platform id
    absent from `exercises`; a kept Retired Exercise as anchor (its merged list)
    and as a list id (never a candidate); the anchor in its own list; `excludeIds`
    holding a list id whose user copy would otherwise be chosen, and holding a user
    copy whose Platform id is in the list; a repeated id; limits 1, 5 and 10; a
    list shorter than the limit; a User Library anchor that shadows nothing. A
    README section describes the file.

#### 24. `apps/mobile/test/domain/exercise_substitutes_golden_test.dart` (Create) and `apps/mobile/test/domain/golden_vector_ownership_test.dart` (Modify)

*   **Proposed Changes**: The Dart runner, mapping each case's `input` to the
    function's named arguments; and `'exercise-substitutes'` in
    `_dartRunnerByDomain`.

#### 25. `apps/server/test/exercise-substitutes.golden.test.mjs` (Create), `apps/server/test/agent-validation.golden.test.mjs` and `apps/server/package.json` (Modify)

*   **Proposed Changes**: The TypeScript runner; `"exercise-substitutes"` in
    `DOMAINS_OWNED_ELSEWHERE`; the runner added to the `test:golden-vectors`
    script.

#### 26. `.github/workflows/ci.yml` and `tools/ci-local.mjs` (Modify)

*   **Proposed Changes**: The `golden_vectors` path filter and the ci-local `golden`
    paths gain `apps/server/src/exercise-substitutes.ts` and
    `apps/server/test/exercise-substitutes.golden.test.mjs`.

#### 27. `apps/server/test/agent-catalog.test.mjs` and `apps/server/test/agent-mcp.test.mjs` (Modify)

*   **Proposed Changes**: With hand-made `substituteLists`, REST and MCP cases: a
    Platform anchor; a shadowing User Library exercise in place of its Platform
    one; a shadowed Platform id as anchor resolving to the user's exercise; a
    User Library exercise that shadows nothing returning an empty list; a
    redirected anchor id; an unknown id returning 404; MCP equal to REST. The MCP
    test's sorted list of tool names gains `agent_list_exercise_substitutes`.

#### 28. Generated contract files (Regenerate)

*   **Proposed Changes**: `packages/contract/openapi.json`,
    `packages/contract/src/agent-client.ts`,
    `apps/mobile/lib/api/perennia_api_client.dart` and the generated block of
    `agent-skills/perennia/references/api-operations.md`, by the contract
    generator; reviewed in the diff.

#### 29. `packages/contract/src/agent-skill-reference.ts`, `packages/contract/scripts/generate-dart-client.ts`, `agent-skills/perennia/scripts/prn-code.mjs`, `agent-skills/perennia/scripts/prn-agent.mjs`, `agent-skills/perennia/SKILL.md` (Modify)

*   **Proposed Changes**: The command name `list-exercise-substitutes`, the MCP name
    and the client method `listAgentExerciseSubstitutes`, wherever
    `listAgentExercises` is listed. In `SKILL.md`, after the paragraph on writing a
    Workout's Sets with `log-workout`: before replacing an exercise for a user,
    offer its Substitutes, leaving out those already in the Workout.

#### 30. `CHANGELOG.md` (Modify)

*   **Proposed Changes**: Under Added: "Agents can list the Substitutes for an
    exercise (`GET /agent/exercises/{exerciseId}/substitutes`, MCP
    `agent_list_exercise_substitutes`)."

### PR 3: Substitutes in the Workout picker

Covers V1, V6 and V8.

#### 31. `apps/mobile/lib/domain/training/training_records.dart` and `apps/mobile/lib/domain/training/exercise_catalog_merge.dart` (Modify)

*   **Proposed Changes**: `ExerciseRecord` gains `final String?
    shadowedPlatformExerciseId` (default null), carried through its constructor
    and `copyWith` like `shadowsPlatformExercise`. `markShadowingUserExercises`
    sets it to the id of the Platform Library exercise whose normalized name
    matches, and to null wherever it clears the flag. Its existing tests gain the
    id assertions.

#### 32. `apps/mobile/lib/data/seeds/platform_exercise_substitutes.dart` (Create)

*   **Type / Scope**: Data loader.
*   **Proposed Changes**: `PlatformExerciseSubstitutesSource` with an asset
    implementation that follows `AssetPlatformExerciseSeedSource`: loads the asset
    once per app process through `rootBundle`, decodes it on the main isolate,
    checks `format` and `formatVersion`, and returns `Map<String, List<String>>`. A
    malformed file or an unknown version returns an empty map after a
    `debugPrint`.

#### 33. `apps/mobile/lib/features/catalog/controllers/exercise_substitutes_providers.dart` (Create)

*   **Proposed Changes**: `platformExerciseSubstitutesSourceProvider` and
    `platformExerciseSubstitutesProvider`, a keep-alive
    `FutureProvider<Map<String, List<String>>>` over the source, as
    `focusStarterExerciseIdsProvider` is. Tests override the source provider.

#### 34. `apps/mobile/lib/app.dart` (Modify)

*   **Proposed Changes**: In the existing post-frame callback, read
    `platformExerciseSubstitutesProvider` once, so the lists load at start.

#### 35. `apps/mobile/lib/features/catalog/widgets/exercise_catalog_picker.dart` (Modify)

*   **Proposed Changes**: Optional `substitutesForExerciseId` and
    `excludeExerciseIds`. In `initState`, the picker reads
    `platformExerciseSubstitutesProvider`'s current value once and keeps it (null
    when not loaded). On each build, when it has lists and an anchor and the
    applied query is empty, it builds `SubstituteCandidate`s from the non-virtual
    sections' exercises, calls `selectSubstitutes` with limit 5, and renders the
    section as [The picker](#the-picker) says: above `_PageSummary`, outside
    `_CatalogSlice` and `_visibleTotalCount`, with its header in
    `Semantics(header: true)`. `_ExercisePickerRow` gains an optional key scope;
    `ExerciseCatalogPicker.substituteRowKey(id)` returns
    `exercise-catalog-substitute-select-$id`.

#### 36. `apps/mobile/lib/features/training/widgets/replace_exercise.dart` (Modify)

*   **Proposed Changes**: Before opening the picker, read the Workout's other
    non-deleted Workout Exercises with
    `repositories.workoutExercises.listActiveForWorkout(workoutId)`, and pass
    `substitutesForExerciseId: workoutExercise.exerciseId` and their exercise ids as
    `excludeExerciseIds`. Nothing after the pick changes.

#### 37. `apps/mobile/lib/l10n/app_en.arb` and generated `app_localizations*.dart` (Modify)

*   **Proposed Changes**: `exerciseSubstitutesFor`: "Substitutes for {name}", with
    an `@exerciseSubstitutesFor` placeholder block as `@exerciseCatalogInFocus`
    has.

#### 38. Tests (Create or Modify)

*   `apps/mobile/test/data/platform_exercise_substitutes_test.dart` (Create): the
    shipped asset parses; a malformed file and an unknown version give an empty
    map.
*   `apps/mobile/test/features/catalog/exercise_catalog_picker_test.dart`
    (Modify), with Platform rows seeded under fixed ids and the source provider
    overridden with hand-made lists, awaited before the picker opens: the section
    shows above the page summary and is not counted in "Showing 1-30 of N"; hides
    while a query is applied; ignores the Focus, Body part and Equipment filters;
    shows a user's customized copy, with its "Customized" caption, in place of the
    Platform exercise; is absent with no Substitutes and when the lists had not
    loaded at open; keys stay unique when a Substitute is also in the list; the
    header has the semantic heading flag.
*   `apps/mobile/test/features/training/replace_exercise_test.dart` and
    `apps/mobile/test/features/home/workout_screen_replace_test.dart` (Modify), with
    the same fixtures: CUJ 1 and CUJ 5; existing cases keep passing.
*   Accessibility, in the picker test: `meetsGuideline` with
    `androidTapTargetGuideline`, `labeledTapTargetGuideline` and
    `textContrastGuideline`, at `TextScaler.linear(2)`, as
    `workout_screen_accessibility_test.dart` does.

#### 39. `CHANGELOG.md`, `docs/designs/plan-guided-logging.md`, this spec and `docs/designs/SITEMAP.md` (Modify)

*   **Proposed Changes**: CHANGELOG under Added: "Replace exercise now suggests up
    to five Substitutes." Plan-Guided Logging's "Replace an exercise" points here
    for the Substitutes section. This spec's Status and its SITEMAP row become
    Current.

## Verification Plan

*   **V1. Gate.** `pnpm ci:local --changed` green before each push. PR 1 and PR 2
    change `.github/workflows/ci.yml`, which is in every path filter, so every job
    runs; PR 3 runs `mobile` and `release_version`. In hosted CI, `contract` is the
    `contract-drift` job and `golden` the `golden_vectors` job.
*   **V2. Tools.** `exercise-substitutes-lib.test.mjs` (item 12).
*   **V3. Data.** `exercise-substitutes-data.test.mjs` (item 11) and
    `build.mjs --check`.
*   **V4. Golden vectors.** `m45-exercise-substitutes.json`, run by Dart and
    TypeScript (items 23-25).
*   **V5. Agent surface.** REST and MCP tests (item 27); the contract drift check.
*   **V6. Picker and catalog tests.** Items 31 and 38.
*   **V7. Acceptance check.** Run once in PR 1, as
    [The acceptance check](#the-acceptance-check) defines; later runs report the
    same figures in the build report and the pull request.
*   **V8. Device check.** On a phone, CUJs 1 to 5 at 360 dp width and at 200% text
    scale, and the time to parse the Substitute file at start on a low-end Android
    device, recorded in the pull request.
*   **Not needed.** Sync simulation: no new synced entity. Kill and reopen: Replace
    in a Workout is covered by Plan-Guided Logging's tests and does not change.

--------------------------------------------------------------------------------

## Appendix A: The question

`ATTRIBUTE_QUESTIONS` holds these seven attributes, in this order. Each question's
`instructions` is its instruction followed by one space and the evidence line below.
Each question's `criteria` maps the option ids below, in this order, to their
definitions, and then `unknown` to `null`. Ids, instructions and definitions are
copied exactly; any change makes every label stale.

**Evidence line:**

> Read `description` first: it says what the exercise actually does, and it decides the answer when it speaks to the question. `exercise` is the name: rely on it where the description is missing or silent. `seed_category` and `seed_equipment` are unreliable hints. `seed_dimensions` is how the exercise is logged today: a useful hint, though load, reps is sometimes a default. Choose `unknown` only when the evidence does not settle it.

### `pattern`

Instruction: "What is the main movement of `exercise`, whatever the apparatus?"

| Option id | Definition |
| :-- | :-- |
| `horizontal_press` | Pressing away from the chest on a flat line with the torso flat or upright, including flat bench press, chest press and push-ups. |
| `incline_press` | Pressing away from the chest upward at an incline between flat and overhead. |
| `decline_press` | Pressing away from the chest downward at a decline. |
| `vertical_press` | Pressing a load overhead along the line of the torso. |
| `fly` | Arms sweep toward each other in an arc with nearly fixed elbows, chest-focused. |
| `dip` | The body lowers and rises between supports by bending and straightening the elbows. |
| `raise` | Arms lift forward or out to the side with nearly fixed elbows, shoulder-focused. |
| `rear_delt_raise` | Arms sweep backward in an arc, with the rear of the shoulder doing the work, including reverse flies and face pulls. |
| `horizontal_pull` | Pulling toward the torso on a horizontal line, including all rows. |
| `vertical_pull` | Pulling down from overhead or the body up to a bar, including pulldowns and pull-ups. |
| `pullover` | Straight or nearly straight arms pull from overhead down in front of the body, including straight-arm pulldowns. |
| `shrug` | Shoulders lift toward the ears. |
| `squat` | Hips and knees bend together with both feet level and the torso carrying or holding the load, including goblet and hack squats. |
| `lunge` | One leg leads and takes most of the load, including split squats, step-ups and Bulgarian squats. |
| `leg_press` | Pushing a platform or sled away with the legs while the torso is supported. |
| `hip_hinge` | Hips move back and forward with little knee bend and the load pulled by the hips, including deadlifts, Romanian deadlifts and good mornings. |
| `hip_thrust` | Hips drive upward from a bent position with the shoulders or back supported, including bridges. |
| `knee_extension` | The knee straightens with the thigh still. |
| `knee_flexion` | The knee bends with the thigh still, including all leg curls. |
| `hip_abduction` | The leg moves out to the side, away from the body's midline. |
| `hip_adduction` | The leg moves in toward the body's midline. |
| `calf_raise` | The heel lifts by pointing the foot. |
| `elbow_flexion` | The elbow bends with the upper arm still, including all arm curls. |
| `elbow_extension` | The elbow straightens with the upper arm still, including pushdowns, kickbacks and skull crushers. |
| `wrist` | The wrist bends, extends or rotates, or the grip works on its own. |
| `trunk_flexion` | The spine curls or the legs lift toward the trunk, including crunches, sit-ups and leg raises. |
| `trunk_rotation` | The torso twists or bends sideways. |
| `anti_movement` | The torso holds still against a force, including planks and pallof presses. |
| `carry` | Walking while holding a load. |
| `olympic` | A snatch, clean or jerk, or a direct variation of one. |
| `plyometric` | Jumping, bounding or throwing for explosive power. |
| `cardio` | Sustained conditioning, including running, cycling, rowing and burpees for time. |
| `stretch` | Lengthening or mobilising tissue, including foam rolling. |
| `other` | A resistance movement that fits none of the other patterns. |

### `muscle`

Instruction: "Which one muscle does most of the work in `exercise`? A grip, angle or stance that shifts the emphasis decides the answer."

| Option id | Definition |
| :-- | :-- |
| `pec_sternal` | The large lower and middle chest, worked by flat and decline presses, dips and flies. |
| `pec_clavicular` | The upper chest, worked by incline presses and low-to-high flies. |
| `delt_anterior` | The front shoulder, worked by overhead presses and front raises. |
| `delt_lateral` | The side shoulder, worked by lateral raises and upright rows. |
| `delt_posterior` | The rear shoulder, worked by reverse flies and face pulls. |
| `lats` | The broad back muscles that draw the upper arm down and back, worked by pulldowns, pull-ups and many rows. |
| `upper_traps` | The muscle between neck and shoulder, worked by shrugs. |
| `mid_back` | The muscles between the shoulder blades, worked by wide rows and scapular retraction. |
| `erectors` | The muscles along the spine, worked by back extensions. |
| `biceps` | The front of the upper arm, worked by supinated curls. |
| `brachialis` | The deep elbow flexors, worked by hammer and reverse curls. |
| `triceps` | The back of the upper arm, worked by pushdowns, kickbacks and close-grip presses. |
| `forearm` | The forearm and grip. |
| `rectus_abdominis` | The front abdominal wall, worked by crunches and leg raises. |
| `obliques` | The sides of the trunk, worked by rotation and side bends. |
| `glute_max` | The large buttock muscle, worked by hip thrusts, bridges and kickbacks. |
| `hip_abductors` | The outer hip muscles, worked by moving the leg out to the side. |
| `hip_adductors` | The inner thigh, worked by moving the leg toward the midline. |
| `hip_flexors` | The muscles that lift the thigh toward the trunk. |
| `quads` | The front of the thigh, worked by squats, leg presses and leg extensions. |
| `hamstrings` | The back of the thigh, worked by leg curls and Romanian deadlifts. |
| `gastrocnemius` | The main calf muscle, worked by straight-leg calf raises. |
| `soleus` | The deep calf muscle, worked by bent-knee calf raises. |
| `whole_body` | No single muscle leads: cardio, Olympic lifts, whole-body conditioning, or a general stretch. |

### `measurement`

Instruction: "How should a set of `exercise` be recorded?"

| Option id | Definition |
| :-- | :-- |
| `external_load_reps` | Repetitions against weight that is added and adjustable: free weights, machines, cables, bands, or a weighted vest or belt on a bodyweight movement. |
| `bodyweight_reps` | Repetitions against the person's own body weight with no added or assisting load. |
| `assisted_load_reps` | Repetitions where a machine, band or partner removes part of body weight, so less help means more progress. |
| `duration` | Held or performed for time with no distance recorded: planks, static holds, stretches, timed intervals. |
| `distance_duration` | Covering a distance over time: running, cycling, rowing, swimming, loaded walks. |
| `completion` | Simply done or not done, with nothing to measure. |

### `mechanics`

Instruction: "How many joints does `exercise` move under load?"

| Option id | Definition |
| :-- | :-- |
| `compound` | Two or more joints move together under load. |
| `isolation` | One joint moves under load. |
| `na` | Not a resistance movement, or nothing moves: stretches, holds, cardio. |

### `purpose`

Instruction: "What is `exercise` mainly done for?"

| Option id | Definition |
| :-- | :-- |
| `strength` | Building strength or muscle against resistance. |
| `mobility` | Stretching, joint range of motion, warm-up flows and activation drills, even when counted in reps. |
| `conditioning` | Sustained effort for the heart and lungs. |
| `power` | Moving explosively: jumps, throws, Olympic lifts. |

### `laterality`

Instruction: "Is each side of the body in `exercise` trained separately?"

| Option id | Definition |
| :-- | :-- |
| `two_sided` | Both sides work at the same time, including two dumbbells moving together. |
| `one_sided` | One limb or side works at a time, including alternating, single-arm and single-leg movements. |

### `standing`

Instruction: "How standard is `exercise` in ordinary gym training?"

| Option id | Definition |
| :-- | :-- |
| `staple` | A standard exercise that most gyms and training programs include, known by this name. |
| `common` | A familiar variation that many lifters know and use. |
| `niche` | An unusual, specialised, branded or rarely programmed variation. |

## Appendix B: The description prompt

Used only if the acceptance check adds descriptions.

`DESCRIBE_PROMPT`, the system prompt, copied exactly (adapted from the pilot's
batch prompt to one exercise per request):

```text
Write a short reference entry for one gym exercise, at the level of detail of a
kinesiology or strength-training anatomy textbook, in your own words. Do not quote
any book.

The user message is a JSON object with name, category, equipment, dimensions and,
when available, source_text.

Reply with exactly these labelled lines, one per line, in this order, and nothing
else:
Implement: <item> (from: name | source text | seed | usual | not stated)
Load: external | body weight only | assisted | not stated
Recorded by: reps | time | distance and time | reps or time
Purpose: strength | mobility | conditioning | power
Setup: ...
Movement: ...
Joint actions: ...
Prime movers: ...
Assisting: ...
Emphasis: ...
Type: compound or isolation; one-sided or two-sided

If you do not recognise the exercise and are working from its name, begin Setup
with "Inferred from the name:".

Implement rule. Use the first of these that applies and name it after "from:":
1. name: the exercise name states the implement.
2. source text: source_text states it.
3. seed: equipment lists something that provides resistance (barbell, dumbbell,
   kettlebell, plate, medicineBall, band, machine, smithMachine, cable). If it
   lists several, write them all with "or". Bench, box, mat, swissBall and bosu
   only support the body, so they do not count unless the movement is loaded
   through them. "bodyweight" in equipment counts as seed and gives "body weight".
4. usual: the name is a standard gym lift that by itself means one usual
   implement in most gyms, such as Overhead Press or Deadlift. Write "usually" in
   Setup.
5. not stated: none of the above. Write "Implement: not stated (from: not
   stated)". Then name no implement anywhere in Setup or Movement, and do not
   assume body weight.

Load rule: dimensions records how the exercise is logged. ["load","reps"] is a
sign it takes added weight, though it is sometimes a default. If the movement
cannot sensibly take added weight, such as a stretch or a dead hang, say "body
weight only". If it needs a weight but no implement is stated, say "external" and
keep the implement as not stated.

Recorded by rule: follow dimensions unless the movement cannot be logged that way.
Use "reps or time" for drills commonly done either way, such as mobility drills.

Purpose rule: stretches, joint mobility drills and warm-up flows are "mobility",
even when they involve reps.

Plain ASCII. Keep the entry under 110 words.
```

`describeInput(exercise, categoryName, wgerText)` is the compact JSON of
`{"name": …, "category": …, "equipment": […], "dimensions": […], "source_text": …}`,
keys in that order: the Category's name or `"none"`, Equipment and Dimension ids in
seed order, and `source_text` only when `wgerText` is not null. The line's
`inputHash` is `shortHash` of this string, and its `promptHash` is `shortHash` of
`DESCRIBE_PROMPT`.

## Appendix C: The pilot's ratings

The 65 pairs the person rated in the pilot, by exact name in `seed.exercises`.
PR 1 resolves them to ids for `ratings.csv`.

| Anchor | Candidate | Rating |
| :-- | :-- | :-- |
| Abductor Machine | Seated Band Hip Abduction | `direct` |
| Barbell Squat | Barbell Standing Lunge | `good` |
| Barbell Squat | Bodyweight Squat | `no` |
| Barbell Squat | Box Squat with Barbell | `good` |
| Barbell Squat | Dumbbell Goblet Squat | `good` |
| Barbell Squat | Dumbbell Rear Lunge | `good` |
| Barbell Squat | Dumbbell Thruster | `direct` |
| Barbell Squat | Front Squat | `good` |
| Barbell Squat | Hack Squat | `direct` |
| Barbell Squat | Kettlebell Goblet Squat | `good` |
| Barbell Squat | Leg Press | `good` |
| Barbell Squat | Smith Machine Split Squat | `good` |
| Barbell Squat | Smith Machine Squat | `direct` |
| Bench Press | Barbell Decline Bench Press | `good` |
| Bench Press | Barbell Incline Bench Press | `good` |
| Bench Press | Barbell Pin Bench Press | `good` |
| Bench Press | Cable Chest Press | `direct` |
| Bench Press | Dumbbell Bench Press | `direct` |
| Bench Press | Dumbbell Decline Bench Press | `good` |
| Bench Press | Incline Bench Press | `good` |
| Bench Press | Machine Chest Press | `direct` |
| Bench Press | Pause Bench Press | `good` |
| Bench Press | Plate-Loaded Decline Chest Press | `direct` |
| Bench Press | Seated Cable Chest Press | `direct` |
| Bench Press | Single-Arm Chest Press | `good` |
| Bench Press | Smith Machine Bench Press | `direct` |
| Bench Press | Smith Machine Decline Bench Press | `direct` |
| Bench Press | Wide-Grip Barbell Bench Press | `good` |
| Bent-Over Barbell Row | Barbell Row (Underhand) | `good` |
| Deadlift | Kettlebell Deadlift | `direct` |
| Hip Thrust | Dumbbell Hip Thrust | `direct` |
| Incline Dumbbell Press | Alternating Incline Dumbbell Chest Press | `good` |
| Incline Dumbbell Press | Barbell Incline Bench Press | `direct` |
| Incline Dumbbell Press | Cable Incline Chest Press | `direct` |
| Incline Dumbbell Press | Dumbbell Bench Press | `good` |
| Incline Dumbbell Press | Dumbbell Decline Bench Press | `no` |
| Incline Dumbbell Press | Dumbbell Floor Press | `good` |
| Incline Dumbbell Press | Dumbbell Incline Hammer Press | `direct` |
| Incline Dumbbell Press | High-Incline Smith Machine Press | `direct` |
| Incline Dumbbell Press | Incline Bench Press | `direct` |
| Incline Dumbbell Press | Incline Smith Press | `direct` |
| Incline Dumbbell Press | Narrow Incline Dumbbell Chest Press | `good` |
| Incline Dumbbell Press | Single-Arm Incline Dumbbell Chest Press | `good` |
| Lat Pulldown | Dumbbell Bent-Over Row | `good` |
| Leg Curl | Standing Hamstring Curl Machine | `direct` |
| Leg Extension | Single-Leg Extension with Stability Ball | `good` |
| Leg Press | Kettlebell Goblet Squat | `good` |
| Leg Press | Leg Press on Hack Machine | `direct` |
| Leg Press | Narrow-Stance Leg Press | `good` |
| Leg Press | Single-Leg Side Glute Press | `no` |
| Leg Press | Wide-Stance Leg Press | `good` |
| Overhead Barbell Press | Sandbag Overhead Press | `good` |
| Pec Deck | Backward Medicine Ball Throw | `no` |
| Pec Deck | Barbell Decline Bench Press | `good` |
| Pec Deck | Barbell Floor Press | `good` |
| Pec Deck | Cable Crossover | `good` |
| Pec Deck | Cable Fly | `direct` |
| Pec Deck | Cable Fly (Lower Chest) | `direct` |
| Pec Deck | Cable Fly (Middle Chest) | `direct` |
| Pec Deck | Cable Fly (Upper Chest) | `good` |
| Pec Deck | Criss Cross Upper Chest Raise | `direct` |
| Pec Deck | Dumbbell Fly | `direct` |
| Pec Deck | Single-Arm Flat Bench Dumbbell Fly | `direct` |
| Romanian Deadlift | Good Morning on the Hack Squat Machine | `good` |
| Triceps Pushdown | Triceps Dumbbell Kickback | `direct` |

*Drafted with EGM*
