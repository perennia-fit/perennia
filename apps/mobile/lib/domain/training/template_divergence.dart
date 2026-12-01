/// Divergence and the Update merge (Exercise Memory, section 7; ROUTINES.md
/// §2, §3.4).
///
/// **Divergence compares structure only.** A [WorkoutStructure] (each
/// Workout Exercise with its Counted Sets, and the Exercise Groups) is
/// compared against a [TemplateMergeSnapshot]: an exercise was added, an
/// entry was removed, an entry's number of sets changed, or group membership
/// changed. Values, load, reps, rest, rounds and exercise order are never
/// compared. Memory fills a Workout's loads from the Last Session and the
/// lifter types reps and loads on the gym floor, so a normal session always
/// differs from the Template in values; comparing them would raise the
/// Finish summary's Update row after every Workout and teach the lifter to
/// ignore it (CUJ 11).
///
/// **The merge never touches existing targets.** [mergeStructureIntoTemplate]
/// returns a [TemplateMergePlan] of per-row operations that grow or shrink an
/// entry's set count, remove and append entries, and rewrite groups. An
/// existing entry keeps its Prescriptions' targets, modes, rests and notes,
/// and its position: the Template is the lifter's authored plan, and
/// Exercise Memory, not the Template, carries what they lifted last time.
/// Load is never written: an appended entry's blocks have their load
/// stripped before adjacent Sets collapse.
///
/// Deliberately pure (no storage, UUID or Activity Log concerns) so the Dart
/// client and the TypeScript twin agree through the `m34-plan-divergence`
/// golden vectors.
library;

import 'template_materialize.dart' show withoutLoad;
import 'training_dimensions.dart';
import 'workout_capture.dart';

/// Version of `m34-plan-divergence.schema.json` consumed by parity runners.
const int templateDivergenceGoldenSchemaVersion = 2;

/// How one planned Prescription slot obtains its values. Mirrors the data
/// layer's `PrescriptionMode` without importing storage types, keeping this
/// comparison pure and storage-independent.
enum TemplateDivergencePrescriptionMode { fixed, copyPrevious }

/// One planned Prescription, in comparable form — the Template side of a
/// divergence comparison.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateDivergencePrescriptionSnapshot {
  const TemplateDivergencePrescriptionSnapshot({
    required this.mode,
    required this.values,
    required this.repeat,
    required this.restAfter,
  });

  final TemplateDivergencePrescriptionMode mode;

  /// Meaningful only for [TemplateDivergencePrescriptionMode.fixed]; a
  /// `copyPrevious` Prescription never stores performed values.
  final LoggedSet values;
  final int repeat;
  final Duration? restAfter;
}

/// One planned Exercise entry and its ordered Prescriptions, as currently
/// stored on the linked Template.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateDivergenceExerciseSnapshot {
  TemplateDivergenceExerciseSnapshot({
    required this.exerciseId,
    required this.exerciseName,
    required Iterable<TemplateDivergencePrescriptionSnapshot> prescriptions,
  }) : prescriptions =
            List<TemplateDivergencePrescriptionSnapshot>.unmodifiable(
          prescriptions,
        );

  final String exerciseId;
  final String exerciseName;
  final List<TemplateDivergencePrescriptionSnapshot> prescriptions;
}

/// One planned Template Group — membership only. `rounds` cannot round-trip
/// through capture (a logged Workout never stores authored rounds; see
/// [CapturedTemplateGroupContent]), so it never participates in comparison.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateDivergenceGroupSnapshot {
  TemplateDivergenceGroupSnapshot({
    required Iterable<String> memberExerciseIds,
  }) : memberExerciseIds = List<String>.unmodifiable(memberExerciseIds);

  final List<String> memberExerciseIds;
}

/// The currently-stored content of the linked Workout Template, in
/// comparable form. Built by the repository from stored Template records;
/// kept separate from those storage types so this comparison stays pure.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateContentSnapshot {
  TemplateContentSnapshot({
    required Iterable<TemplateDivergenceExerciseSnapshot> exercises,
    required Iterable<TemplateDivergenceGroupSnapshot> groups,
  })  : exercises = List<TemplateDivergenceExerciseSnapshot>.unmodifiable(
          exercises,
        ),
        groups = List<TemplateDivergenceGroupSnapshot>.unmodifiable(groups);

  final List<TemplateDivergenceExerciseSnapshot> exercises;
  final List<TemplateDivergenceGroupSnapshot> groups;
}

/// One Exercise named in a divergence diff summary.
final class TemplateDivergenceExerciseRef {
  const TemplateDivergenceExerciseRef({
    required this.exerciseId,
    required this.exerciseName,
  });

  final String exerciseId;
  final String exerciseName;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TemplateDivergenceExerciseRef &&
            other.exerciseId == exerciseId &&
            other.exerciseName == exerciseName;
  }

  @override
  int get hashCode => Object.hash(exerciseId, exerciseName);
}

/// `capture(workout) != the linked Template's content` (ROUTINES.md §2,
/// §3.4).
///
/// `changedExercises` covers Exercises present in both whose Sets differ —
/// counted by name, not itemized by Set, because v1 offers no diff
/// cherry-picking (the Template editor covers surgery). A `copyPrevious`
/// Prescription matches any performed values for the Set positions it
/// covers; only its Set count and planned rest participate. Group `rounds`
/// never participates (capture cannot recover it); only membership does.
final class TemplateDivergenceResult {
  const TemplateDivergenceResult({
    required this.addedExercises,
    required this.removedExercises,
    required this.changedExercises,
    required this.groupsChanged,
  });

  final List<TemplateDivergenceExerciseRef> addedExercises;
  final List<TemplateDivergenceExerciseRef> removedExercises;
  final List<TemplateDivergenceExerciseRef> changedExercises;
  final bool groupsChanged;

  bool get hasDivergence =>
      addedExercises.isNotEmpty ||
      removedExercises.isNotEmpty ||
      changedExercises.isNotEmpty ||
      groupsChanged;
}

/// One reconciled Prescription for the Update verb: capture's performed
/// values, re-tagged `copyPrevious` when every Set position it covers was
/// planned that way and remains unresolved (ROUTINES.md §2 — Update
/// "preserving copy-previous modes").
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateUpdatePrescriptionContent {
  const TemplateUpdatePrescriptionContent({
    required this.mode,
    required this.values,
    required this.repeat,
    required this.restAfter,
  });

  final TemplateDivergencePrescriptionMode mode;
  final LoggedSet values;
  final int repeat;
  final Duration? restAfter;
}

@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateUpdateExerciseContent {
  TemplateUpdateExerciseContent({
    required this.exerciseId,
    required Iterable<TemplateUpdatePrescriptionContent> prescriptions,
  }) : prescriptions = List<TemplateUpdatePrescriptionContent>.unmodifiable(
          prescriptions,
        );

  final String exerciseId;
  final List<TemplateUpdatePrescriptionContent> prescriptions;
}

/// Group content mirrors [CapturedTemplateGroupContent] exactly: rounds
/// always collapse to 1 (v1 Update is capture-replace, so a superset's
/// authored rounds cannot survive any more than a fresh capture's can).
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateUpdateGroupContent {
  TemplateUpdateGroupContent({
    required this.name,
    required this.colorHex,
    required Iterable<int> memberExerciseIndexes,
  }) : memberExerciseIndexes = List<int>.unmodifiable(memberExerciseIndexes);

  static const int rounds = 1;

  final String name;
  final String colorHex;
  final List<int> memberExerciseIndexes;
}

/// The complete Update-verb content tree: capture-replace of the linked
/// Template's content, with `copyPrevious` modes preserved wherever valid.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateUpdateContent {
  TemplateUpdateContent({
    required Iterable<TemplateUpdateExerciseContent> exercises,
    required Iterable<TemplateUpdateGroupContent> groups,
  })  : exercises = List<TemplateUpdateExerciseContent>.unmodifiable(
          exercises,
        ),
        groups = List<TemplateUpdateGroupContent>.unmodifiable(groups);

  final List<TemplateUpdateExerciseContent> exercises;
  final List<TemplateUpdateGroupContent> groups;
}

/// Both halves of the plan-learns-from-fact loop, computed in one pass so
/// the Finish prompt's diff and the Update verb's write always agree.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
final class TemplateDivergenceComparison {
  const TemplateDivergenceComparison({
    required this.divergence,
    required this.updatedContent,
  });

  final TemplateDivergenceResult divergence;
  final TemplateUpdateContent updatedContent;
}

/// One Counted Set of a Workout Exercise, in plan order: its values and its
/// planned rest. Only an appended entry's blocks read them; divergence
/// counts Sets and never compares their values.
final class WorkoutStructureSet {
  const WorkoutStructureSet({
    required this.values,
    required this.plannedRestAfter,
  });

  /// Performed values for a Performed Set, planned values for a Planned Set.
  final LoggedSet values;
  final Duration? plannedRestAfter;
}

/// One Workout Exercise and its Counted Sets: the Sets that are not deleted,
/// performed or planned. A Not done or unlogged Planned Set still counts; a
/// swiped-away Planned Set is deleted and does not.
final class WorkoutStructureExercise {
  WorkoutStructureExercise({
    required this.exerciseId,
    required this.exerciseName,
    required Iterable<WorkoutStructureSet> sets,
  }) : sets = List<WorkoutStructureSet>.unmodifiable(sets);

  final String exerciseId;
  final String exerciseName;
  final List<WorkoutStructureSet> sets;

  int get countedSets => sets.length;
}

/// One Exercise Group of the Workout, by member exercise.
final class WorkoutStructureGroup {
  WorkoutStructureGroup({
    required this.name,
    required this.colorHex,
    required Iterable<String> memberExerciseIds,
  }) : memberExerciseIds = List<String>.unmodifiable(memberExerciseIds);

  final String name;
  final String colorHex;
  final List<String> memberExerciseIds;
}

/// The Workout side of divergence: its Workout Exercises in order and its
/// Exercise Groups. The repository builds it from rows, never from
/// [captureWorkout], so a Not done Planned Set keeps counting.
final class WorkoutStructure {
  WorkoutStructure({
    required Iterable<WorkoutStructureExercise> exercises,
    required Iterable<WorkoutStructureGroup> groups,
  })  : exercises = List<WorkoutStructureExercise>.unmodifiable(exercises),
        groups = List<WorkoutStructureGroup>.unmodifiable(groups);

  final List<WorkoutStructureExercise> exercises;
  final List<WorkoutStructureGroup> groups;
}

/// One stored Prescription of a Template entry. [targets] never carries a
/// load: the constructor drops it, so no merge can copy a stored Template
/// load anywhere.
final class TemplateMergePrescription {
  TemplateMergePrescription({
    required this.id,
    required this.position,
    required this.mode,
    required LoggedSet targets,
    required this.repeat,
    required this.restAfter,
  }) : targets = withoutLoad(targets);

  final String id;
  final int position;
  final TemplateDivergencePrescriptionMode mode;

  /// Empty for a copy-previous Prescription.
  final LoggedSet targets;
  final int repeat;
  final Duration? restAfter;
}

/// One stored Template exercise entry and its Prescriptions.
final class TemplateMergeEntry {
  TemplateMergeEntry({
    required this.entryId,
    required this.exerciseId,
    required this.exerciseName,
    required this.position,
    required Iterable<TemplateMergePrescription> prescriptions,
  }) : prescriptions = List<TemplateMergePrescription>.unmodifiable(
          prescriptions,
        );

  final String entryId;
  final String exerciseId;
  final String exerciseName;
  final int position;
  final List<TemplateMergePrescription> prescriptions;

  /// The entry's planned count: the sum of its Prescriptions' `repeat`.
  int get plannedCount => prescriptions.fold<int>(
        0,
        (sum, prescription) => sum + prescription.repeat,
      );
}

/// One stored Template Group, by member exercise.
final class TemplateMergeGroup {
  TemplateMergeGroup({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.rounds,
    required Iterable<String> memberExerciseIds,
  }) : memberExerciseIds = List<String>.unmodifiable(memberExerciseIds);

  final String id;
  final String name;
  final String colorHex;
  final int rounds;
  final List<String> memberExerciseIds;
}

/// The Template side of divergence and the merge, with the ids the merge's
/// operations name. Groups are listed in Template group order.
final class TemplateMergeSnapshot {
  TemplateMergeSnapshot({
    required Iterable<TemplateMergeEntry> exercises,
    required Iterable<TemplateMergeGroup> groups,
  })  : exercises = List<TemplateMergeEntry>.unmodifiable(exercises),
        groups = List<TemplateMergeGroup>.unmodifiable(groups);

  final List<TemplateMergeEntry> exercises;
  final List<TemplateMergeGroup> groups;
}

/// One fixed Prescription of an appended entry. Mode is always fixed.
final class TemplateMergeBlock {
  const TemplateMergeBlock({
    required this.targets,
    required this.repeat,
    required this.restAfter,
  });

  final LoggedSet targets;
  final int repeat;
  final Duration? restAfter;
}

/// One per-row write of the Update merge, applied in [TemplateMergePlan]
/// order.
sealed class TemplateMergeOp {
  const TemplateMergeOp();
}

/// The entry's set count went up by [n]: add [n] to the `repeat` of its
/// last Prescription, so the new sets take that Prescription's targets.
/// When the entry has no Prescription, [prescriptionId] is null: add one
/// fixed Prescription with no targets and `repeat` [n].
final class GrowRepeat extends TemplateMergeOp {
  const GrowRepeat({
    required this.entryId,
    required this.prescriptionId,
    required this.n,
  });

  final String entryId;
  final String? prescriptionId;
  final int n;
}

/// The entry's set count went down by [n]: sets come off the last
/// Prescription first, a Prescription that reaches 0 is deleted, and the
/// rest come off the one before.
final class ShrinkFromEnd extends TemplateMergeOp {
  const ShrinkFromEnd({required this.entryId, required this.n});

  final String entryId;
  final int n;
}

/// A removed exercise entry.
final class RemoveEntry extends TemplateMergeOp {
  const RemoveEntry({required this.entryId});

  final String entryId;
}

/// An added exercise, appended at the end of the Template.
final class AppendEntry extends TemplateMergeOp {
  AppendEntry({
    required this.exerciseId,
    required Iterable<TemplateMergeBlock> blocks,
  }) : blocks = List<TemplateMergeBlock>.unmodifiable(blocks);

  final String exerciseId;
  final List<TemplateMergeBlock> blocks;
}

/// A Template Group whose membership is unchanged; its rounds are kept.
final class KeepGroup extends TemplateMergeOp {
  const KeepGroup({required this.groupId});

  final String groupId;
}

/// A changed or new group, written with the Workout group's name and color
/// and [rounds] 1. [groupId] names the Template Group it rewrites, or is
/// null for a new one.
final class WriteGroup extends TemplateMergeOp {
  WriteGroup({
    required this.groupId,
    required Iterable<String> memberExerciseIds,
    required this.name,
    required this.colorHex,
  }) : memberExerciseIds = List<String>.unmodifiable(memberExerciseIds);

  static const int rounds = 1;

  final String? groupId;
  final List<String> memberExerciseIds;
  final String name;
  final String colorHex;
}

/// A Template Group that no Workout group keeps or rewrites.
final class DissolveGroup extends TemplateMergeOp {
  const DissolveGroup({required this.groupId});

  final String groupId;
}

/// The ordered operations of one Update merge.
final class TemplateMergePlan {
  TemplateMergePlan({required Iterable<TemplateMergeOp> ops})
      : ops = List<TemplateMergeOp>.unmodifiable(ops);

  final List<TemplateMergeOp> ops;
}

/// Divergence and the merge, computed in one pass so the Finish summary's
/// row and the Update write always agree.
final class TemplateStructureComparison {
  const TemplateStructureComparison({
    required this.divergence,
    required this.mergePlan,
  });

  final TemplateDivergenceResult divergence;
  final TemplateMergePlan mergePlan;
}

/// Compares a Template's structure with one Workout's and plans the Update
/// merge (Exercise Memory, section 7).
///
/// Entries pair with Workout Exercises by exercise id; when an exercise
/// appears more than once, the k-th Workout Exercise pairs with the k-th
/// entry in Template order.
///
/// *   **Added:** a Workout Exercise with no entry, in Workout order.
/// *   **Removed:** an entry with no Workout Exercise, or with one that has
///     zero Counted Sets while the entry plans more than zero, in Template
///     order.
/// *   **Changed:** paired, and the Counted Sets differ from the planned
///     count, in Workout order.
/// *   **Groups changed:** the membership keys differ. A Workout group
///     counts only its members that stay in the Template, and is no group
///     with fewer than 2 of them.
///
/// The plan's op order is fixed: dissolve, remove, grow or shrink (Template
/// order), append (Workout order), write groups (Workout group order), keep
/// groups (Template group order).
TemplateStructureComparison mergeStructureIntoTemplate(
  TemplateMergeSnapshot template,
  WorkoutStructure workout,
) {
  final entries = _sortedByPosition(
    template.exercises,
    (entry) => entry.position,
  );

  // Pair the k-th Workout Exercise of an exercise with its k-th entry.
  final unpairedEntries = <String, List<int>>{};
  for (var index = 0; index < entries.length; index += 1) {
    unpairedEntries.putIfAbsent(entries[index].exerciseId, () => []).add(
          index,
        );
  }
  final entryForWorkout = <int?>[];
  final workoutForEntry = <int, int>{};
  for (var index = 0; index < workout.exercises.length; index += 1) {
    final queue = unpairedEntries[workout.exercises[index].exerciseId];
    if (queue == null || queue.isEmpty) {
      entryForWorkout.add(null);
      continue;
    }
    final entryIndex = queue.removeAt(0);
    entryForWorkout.add(entryIndex);
    workoutForEntry[entryIndex] = index;
  }

  final removedEntryIndexes = <int>{};
  for (var index = 0; index < entries.length; index += 1) {
    final workoutIndex = workoutForEntry[index];
    if (workoutIndex == null ||
        (workout.exercises[workoutIndex].countedSets == 0 &&
            entries[index].plannedCount > 0)) {
      removedEntryIndexes.add(index);
    }
  }

  final addedExercises = <TemplateDivergenceExerciseRef>[];
  final changedExercises = <TemplateDivergenceExerciseRef>[];
  final survivingExerciseIds = <String>{};
  for (var index = 0; index < workout.exercises.length; index += 1) {
    final exercise = workout.exercises[index];
    final entryIndex = entryForWorkout[index];
    final ref = TemplateDivergenceExerciseRef(
      exerciseId: exercise.exerciseId,
      exerciseName: exercise.exerciseName,
    );
    if (entryIndex == null) {
      addedExercises.add(ref);
      survivingExerciseIds.add(exercise.exerciseId);
      continue;
    }
    if (removedEntryIndexes.contains(entryIndex)) {
      continue;
    }
    survivingExerciseIds.add(exercise.exerciseId);
    if (exercise.countedSets != entries[entryIndex].plannedCount) {
      changedExercises.add(ref);
    }
  }
  final removedExercises = <TemplateDivergenceExerciseRef>[
    for (var index = 0; index < entries.length; index += 1)
      if (removedEntryIndexes.contains(index))
        TemplateDivergenceExerciseRef(
          exerciseId: entries[index].exerciseId,
          exerciseName: entries[index].exerciseName,
        ),
  ];

  // A Workout group keeps only members that stay in the Template.
  final workoutGroups = <WorkoutStructureGroup>[
    for (final group in workout.groups)
      if (_survivingMembers(group.memberExerciseIds, survivingExerciseIds)
          case final members when members.length >= 2)
        WorkoutStructureGroup(
          name: group.name,
          colorHex: group.colorHex,
          memberExerciseIds: members,
        ),
  ];
  final templateKeys = _groupKeySet(
    template.groups.map((group) => group.memberExerciseIds),
  );
  final workoutKeys = _groupKeySet(
    workoutGroups.map((group) => group.memberExerciseIds),
  );
  final groupsChanged = templateKeys.length != workoutKeys.length ||
      !templateKeys.containsAll(workoutKeys);

  // Keeps first, so a rewrite never takes a group another one keeps.
  final matchedTemplateGroups = List<bool>.filled(
    template.groups.length,
    false,
  );
  final keptGroupFor = List<int?>.filled(workoutGroups.length, null);
  for (var index = 0; index < workoutGroups.length; index += 1) {
    final key = _groupKey(workoutGroups[index].memberExerciseIds);
    for (var t = 0; t < template.groups.length; t += 1) {
      if (!matchedTemplateGroups[t] &&
          _groupKey(template.groups[t].memberExerciseIds) == key) {
        matchedTemplateGroups[t] = true;
        keptGroupFor[index] = t;
        break;
      }
    }
  }
  final writeOps = <WriteGroup>[];
  for (var index = 0; index < workoutGroups.length; index += 1) {
    if (keptGroupFor[index] != null) {
      continue;
    }
    final group = workoutGroups[index];
    final members = group.memberExerciseIds.toSet();
    String? reusedId;
    for (var t = 0; t < template.groups.length; t += 1) {
      if (!matchedTemplateGroups[t] &&
          template.groups[t].memberExerciseIds.any(members.contains)) {
        matchedTemplateGroups[t] = true;
        reusedId = template.groups[t].id;
        break;
      }
    }
    writeOps.add(
      WriteGroup(
        groupId: reusedId,
        memberExerciseIds: group.memberExerciseIds,
        name: group.name,
        colorHex: group.colorHex,
      ),
    );
  }

  final ops = <TemplateMergeOp>[
    for (var t = 0; t < template.groups.length; t += 1)
      if (!matchedTemplateGroups[t])
        DissolveGroup(groupId: template.groups[t].id),
    for (var index = 0; index < entries.length; index += 1)
      if (removedEntryIndexes.contains(index))
        RemoveEntry(entryId: entries[index].entryId),
  ];
  for (var index = 0; index < entries.length; index += 1) {
    final workoutIndex = workoutForEntry[index];
    if (workoutIndex == null || removedEntryIndexes.contains(index)) {
      continue;
    }
    final entry = entries[index];
    final difference =
        workout.exercises[workoutIndex].countedSets - entry.plannedCount;
    if (difference > 0) {
      final prescriptions = _sortedByPosition(
        entry.prescriptions,
        (prescription) => prescription.position,
      );
      ops.add(
        GrowRepeat(
          entryId: entry.entryId,
          prescriptionId: prescriptions.isEmpty ? null : prescriptions.last.id,
          n: difference,
        ),
      );
    } else if (difference < 0) {
      ops.add(ShrinkFromEnd(entryId: entry.entryId, n: -difference));
    }
  }
  for (var index = 0; index < workout.exercises.length; index += 1) {
    if (entryForWorkout[index] != null) {
      continue;
    }
    final exercise = workout.exercises[index];
    ops.add(
      AppendEntry(
        exerciseId: exercise.exerciseId,
        blocks: _appendBlocks(exercise.sets),
      ),
    );
  }
  ops.addAll(writeOps);
  for (var t = 0; t < template.groups.length; t += 1) {
    if (keptGroupFor.contains(t)) {
      ops.add(KeepGroup(groupId: template.groups[t].id));
    }
  }

  return TemplateStructureComparison(
    divergence: TemplateDivergenceResult(
      addedExercises: List<TemplateDivergenceExerciseRef>.unmodifiable(
        addedExercises,
      ),
      removedExercises: List<TemplateDivergenceExerciseRef>.unmodifiable(
        removedExercises,
      ),
      changedExercises: List<TemplateDivergenceExerciseRef>.unmodifiable(
        changedExercises,
      ),
      groupsChanged: groupsChanged,
    ),
    mergePlan: TemplateMergePlan(ops: ops),
  );
}

/// [items] sorted by [position], ties kept in list order.
List<T> _sortedByPosition<T>(Iterable<T> items, int Function(T) position) {
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final byPosition = position(a.$2).compareTo(position(b.$2));
      return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}

List<String> _survivingMembers(
  List<String> memberExerciseIds,
  Set<String> survivingExerciseIds,
) {
  final seen = <String>{};
  return [
    for (final id in memberExerciseIds)
      if (survivingExerciseIds.contains(id) && seen.add(id)) id,
  ];
}

/// Capture's blocks for an appended exercise: load stripped from each Set
/// first, then adjacent Sets with equal values and planned rest collapse.
/// An exercise with no Sets gets one block with no targets, repeat 1.
List<TemplateMergeBlock> _appendBlocks(List<WorkoutStructureSet> sets) {
  if (sets.isEmpty) {
    return [
      TemplateMergeBlock(
        targets: LoggedSet.completion(),
        repeat: 1,
        restAfter: null,
      ),
    ];
  }
  final blocks = <TemplateMergeBlock>[];
  for (final set in sets) {
    final targets = withoutLoad(set.values);
    if (blocks.isNotEmpty &&
        blocks.last.targets == targets &&
        blocks.last.restAfter == set.plannedRestAfter) {
      final previous = blocks.removeLast();
      blocks.add(
        TemplateMergeBlock(
          targets: previous.targets,
          repeat: previous.repeat + 1,
          restAfter: previous.restAfter,
        ),
      );
      continue;
    }
    blocks.add(
      TemplateMergeBlock(
        targets: targets,
        repeat: 1,
        restAfter: set.plannedRestAfter,
      ),
    );
  }
  return blocks;
}

/// Compares a Template's currently-stored content against one performed
/// Workout, reusing [captureWorkout] as the single fact-projection function.
@Deprecated('Exercise Memory PR 2: removed with the repository rewire')
TemplateDivergenceComparison compareTemplateToWorkout({
  required TemplateContentSnapshot template,
  required WorkoutCaptureSnapshot workout,
}) {
  final captured = captureWorkout(workout);
  final capturedExerciseIdByIndex = <String>[
    for (final exercise in captured.exercises) exercise.exerciseId,
  ];
  final capturedNameByExerciseId = <String, String>{
    for (final exercise in workout.exercises)
      exercise.exerciseId: exercise.exerciseName,
  };
  final templateByExerciseId = <String, TemplateDivergenceExerciseSnapshot>{
    for (final exercise in template.exercises) exercise.exerciseId: exercise,
  };
  final capturedExerciseIds = capturedExerciseIdByIndex.toSet();

  final addedExercises = <TemplateDivergenceExerciseRef>[];
  final changedExercises = <TemplateDivergenceExerciseRef>[];
  final updatedExercises = <TemplateUpdateExerciseContent>[];

  for (final exercise in captured.exercises) {
    final name =
        capturedNameByExerciseId[exercise.exerciseId] ?? exercise.exerciseId;
    final templateExercise = templateByExerciseId[exercise.exerciseId];
    if (templateExercise == null) {
      addedExercises.add(
        TemplateDivergenceExerciseRef(
          exerciseId: exercise.exerciseId,
          exerciseName: name,
        ),
      );
      updatedExercises.add(_updateExerciseFromCaptureOnly(exercise));
      continue;
    }

    // Interim structural count until the repository moves to
    // [mergeStructureIntoTemplate]; values and rest are no longer compared.
    final plannedCount = templateExercise.prescriptions.fold<int>(
      0,
      (sum, prescription) => sum + prescription.repeat,
    );
    if (exercise.expandPrescriptions().length != plannedCount) {
      changedExercises.add(
        TemplateDivergenceExerciseRef(
          exerciseId: exercise.exerciseId,
          exerciseName: name,
        ),
      );
    }
    updatedExercises.add(_updateExerciseFromCaptureOnly(exercise));
  }

  final removedExercises = <TemplateDivergenceExerciseRef>[
    for (final exercise in template.exercises)
      if (!capturedExerciseIds.contains(exercise.exerciseId))
        TemplateDivergenceExerciseRef(
          exerciseId: exercise.exerciseId,
          exerciseName: exercise.exerciseName,
        ),
  ];

  final groupsChanged = _groupsDiffer(
    template.groups,
    captured.groups,
    capturedExerciseIdByIndex,
  );

  return TemplateDivergenceComparison(
    divergence: TemplateDivergenceResult(
      addedExercises: List<TemplateDivergenceExerciseRef>.unmodifiable(
        addedExercises,
      ),
      removedExercises: removedExercises,
      changedExercises: List<TemplateDivergenceExerciseRef>.unmodifiable(
        changedExercises,
      ),
      groupsChanged: groupsChanged,
    ),
    updatedContent: TemplateUpdateContent(
      exercises: updatedExercises,
      groups: captured.groups.map(
        (group) => TemplateUpdateGroupContent(
          name: group.name,
          colorHex: group.colorHex,
          memberExerciseIndexes: group.memberExerciseIndexes,
        ),
      ),
    ),
  );
}

TemplateUpdateExerciseContent _updateExerciseFromCaptureOnly(
  CapturedTemplateExerciseContent exercise,
) {
  return TemplateUpdateExerciseContent(
    exerciseId: exercise.exerciseId,
    prescriptions: exercise.prescriptions.map(
      (prescription) => TemplateUpdatePrescriptionContent(
        mode: TemplateDivergencePrescriptionMode.fixed,
        values: withoutLoad(prescription.values),
        repeat: prescription.repeat,
        restAfter: prescription.restAfter,
      ),
    ),
  );
}

bool _groupsDiffer(
  List<TemplateDivergenceGroupSnapshot> templateGroups,
  List<CapturedTemplateGroupContent> capturedGroups,
  List<String> capturedExerciseIdByIndex,
) {
  final templateKeys = _groupKeySet(
    templateGroups.map((group) => group.memberExerciseIds),
  );
  final capturedKeys = _groupKeySet(
    capturedGroups.map(
      (group) => group.memberExerciseIndexes.map(
        (index) => capturedExerciseIdByIndex[index],
      ),
    ),
  );
  if (templateKeys.length != capturedKeys.length) {
    return true;
  }
  return !templateKeys.containsAll(capturedKeys);
}

/// Groups compare by their sorted member exercise ids; rounds, names and
/// colors never participate.
Set<String> _groupKeySet(Iterable<Iterable<String>> groups) {
  return groups.map(_groupKey).toSet();
}

String _groupKey(Iterable<String> memberIds) {
  final sorted = memberIds.toList()..sort();
  return sorted.join('\x00');
}
