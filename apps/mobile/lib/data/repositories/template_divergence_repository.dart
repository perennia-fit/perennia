part of 'training_repositories.dart';

/// One divergence result for the Finish summary's Update row and the Workout
/// menu's "Update template" dialog (ROUTINES.md §3.4).
final class TemplateDivergenceSummary {
  const TemplateDivergenceSummary({
    required this.workoutId,
    required this.workoutTemplateId,
    required this.templateName,
    required this.divergence,
  });

  final String workoutId;
  final String workoutTemplateId;
  final String templateName;
  final TemplateDivergenceResult divergence;

  bool get hasDivergence => divergence.hasDivergence;
}

/// Identities touched by one atomic Update-template-from-workout batch.
final class TemplateUpdateFromWorkoutResult {
  const TemplateUpdateFromWorkoutResult({
    required this.workoutTemplateId,
    required this.activityBatchId,
  });

  final String workoutTemplateId;
  final String activityBatchId;
}

/// Divergence (read) and Update (write) for the plan-learns-from-fact loop
/// closed at Finish (docs/designs/exercise-memory.md, section 7;
/// ROUTINES.md §2, §3.4).
///
/// Divergence is structural: exercises added or removed, a changed number of
/// Counted Sets, or changed Exercise Group membership. Update is a
/// structural merge of that difference into the Template, never a
/// capture-replace: existing entries keep their notes, targets, modes, rests,
/// positions and their Template Exercise and Prescription ids, and no
/// Prescription it writes carries a load.
///
/// Both operations require an existing [TemplateLinkRecord] for the Workout
/// — there is deliberately no implicit or automatic path; the app and the
/// agent surface alike must ask for this explicitly. Neither method throws
/// when the Workout simply isn't linked or the linked Template has since
/// been archived: they resolve to `null` so callers (the Finish flow, the
/// overflow menu) can treat "not applicable" as a normal, silent outcome
/// rather than an error.
final class TemplateDivergenceRepository {
  TemplateDivergenceRepository._(this._repositories)
      : _snapshotLoader = _WorkoutCaptureSnapshotLoader(
          _repositories.database,
        );

  final TrainingRepositories _repositories;
  final _WorkoutCaptureSnapshotLoader _snapshotLoader;

  AppDatabase get _database => _repositories.database;

  /// Compares the Workout's structure against its linked Template's
  /// currently-stored structure. `null` when the Workout has no active
  /// Template Link, the linked Template no longer exists, or the Workout
  /// holds one exercise twice.
  Future<TemplateDivergenceSummary?> summaryForWorkout(
    String workoutId,
  ) async {
    final resolved = await _resolveLinkedTemplate(workoutId);
    if (resolved == null) {
      return null;
    }
    final structure = await _snapshotLoader.loadStructure(workoutId);
    if (_holdsAnExerciseTwice(structure)) {
      return null;
    }
    final comparison = mergeStructureIntoTemplate(
      _templateMergeSnapshotFromRecord(resolved.template),
      structure,
    );
    return TemplateDivergenceSummary(
      workoutId: workoutId,
      workoutTemplateId: resolved.template.id,
      templateName: resolved.template.name,
      divergence: comparison.divergence,
    );
  }

  /// Merges this Workout's structure into its linked Template
  /// (docs/designs/exercise-memory.md, section 7): grows or shrinks an
  /// entry's set count, removes and appends entries, and rewrites changed
  /// Exercise Groups, through the per-row Template methods.
  ///
  /// It never replaces the Template's content: entry notes, Template
  /// Exercise and Prescription ids, existing targets and the order of
  /// existing entries all survive. Every write shares one Activity Log
  /// batch inside one transaction, so it is all-or-nothing and one Undo of
  /// [TemplateUpdateFromWorkoutResult.activityBatchId] reverses the whole
  /// merge. `null` when the Workout has no active Template Link, the linked
  /// Template no longer exists, or the Workout holds one exercise twice.
  Future<TemplateUpdateFromWorkoutResult?> updateTemplateFromWorkout(
    String workoutId, {
    String actor = 'app',
    String? batchId,
  }) {
    final context = _repositories._writeContexts.create(
      actor: actor,
      batchId: batchId,
    );
    return _database.transaction(() async {
      final resolved = await _resolveLinkedTemplate(workoutId);
      if (resolved == null) {
        return null;
      }
      final structure = await _snapshotLoader.loadStructure(workoutId);
      if (_holdsAnExerciseTwice(structure)) {
        return null;
      }
      final comparison = mergeStructureIntoTemplate(
        _templateMergeSnapshotFromRecord(resolved.template),
        structure,
      );
      await _applyMergePlan(
        resolved.template,
        comparison.mergePlan,
        context,
      );
      return TemplateUpdateFromWorkoutResult(
        workoutTemplateId: resolved.template.id,
        activityBatchId: context.batchId,
      );
    });
  }

  /// Whether [structure] holds one exercise in two Workout Exercises. A
  /// Template holds an exercise at most once (`_addExerciseDraft`), so such
  /// a Workout has no Update: divergence and Update both resolve to `null`,
  /// as the server rejects it with `capture_exercise_id_duplicate`
  /// (docs/designs/exercise-memory.md, section 7).
  static bool _holdsAnExerciseTwice(WorkoutStructure structure) {
    final seen = <String>{};
    return structure.exercises
        .any((exercise) => !seen.add(exercise.exerciseId));
  }

  /// Applies [plan] in the order that keeps every per-row write valid:
  ///
  /// 1. dissolve groups;
  /// 2. free the members leaving a rewritten group, so neither
  ///    `removeExercise` (which refuses a grouped entry) nor
  ///    `updateTemplateGroup` (which refuses a member held by another group)
  ///    trips over them;
  /// 3. remove entries;
  /// 4. grow or shrink set counts;
  /// 5. append entries;
  /// 6. write groups, members resolved to Template Exercise ids, appended
  ///    entries included;
  /// 7. keep groups (no write).
  Future<void> _applyMergePlan(
    WorkoutTemplateRecord template,
    TemplateMergePlan plan,
    WriteContext context,
  ) async {
    final templates = _repositories.workoutTemplates;
    final actor = context.actor;
    final batchId = context.batchId;
    final entriesById = <String, TemplateExerciseRecord>{
      for (final entry in template.exercises) entry.id: entry,
    };
    final groupsById = <String, TemplateGroupRecord>{
      for (final group in template.groups) group.id: group,
    };
    final ops = plan.ops;

    for (final op in ops.whereType<DissolveGroup>()) {
      await templates.dissolveTemplateGroup(
        op.groupId,
        actor: actor,
        batchId: batchId,
      );
    }

    // Group members resolve to the first surviving entry of their exercise,
    // in Template order, then to an appended one: the same rule as the
    // server's `mergePlanRows`, so a Template holding one exercise
    // twice groups the same entry on both sides.
    final removedEntryIds = <String>{
      for (final op in ops.whereType<RemoveEntry>()) op.entryId,
    };
    final templateExerciseIdByExerciseId = <String, String>{};
    for (final entry in template.exercises) {
      if (!removedEntryIds.contains(entry.id)) {
        templateExerciseIdByExerciseId.putIfAbsent(
          entry.exerciseId,
          () => entry.id,
        );
      }
    }
    for (final op in ops.whereType<WriteGroup>()) {
      final groupId = op.groupId;
      if (groupId == null) {
        continue;
      }
      final staying = <String>{
        for (final exerciseId in op.memberExerciseIds)
          if (templateExerciseIdByExerciseId[exerciseId] case final id?) id,
      };
      final members = await templates
          ._activeTemplateGroupMemberRows(groupId: groupId)
          .get();
      for (final member in members) {
        if (!staying.contains(member.templateExerciseId)) {
          await templates._archiveTemplateGroupMember(member, context);
        }
      }
    }

    for (final op in ops.whereType<RemoveEntry>()) {
      await templates.removeExercise(
        op.entryId,
        actor: actor,
        batchId: batchId,
      );
    }

    for (final op in ops) {
      switch (op) {
        case GrowRepeat(:final entryId, :final prescriptionId, :final n):
          final prescription = prescriptionId == null
              ? null
              : entriesById[entryId]!
                  .prescriptions
                  .firstWhere((candidate) => candidate.id == prescriptionId);
          if (prescription == null) {
            await templates._addPrescription(
              entryId,
              PrescriptionDraft(
                mode: PrescriptionMode.fixed,
                values: LoggedSet.completion(),
                repeat: n,
              ),
              actor: actor,
              batchId: batchId,
              exercisePolicy: _historicalFact,
            );
          } else {
            await templates._updatePrescription(
              prescription.id,
              _prescriptionDraftFromRecord(
                prescription,
                repeat: prescription.repeat + n,
              ),
              actor: actor,
              batchId: batchId,
              exercisePolicy: _historicalFact,
            );
          }
        case ShrinkFromEnd(:final entryId, :final n):
          final prescriptions = [...entriesById[entryId]!.prescriptions]
            ..sort(_byPositionThenId);
          var remaining = n;
          for (final prescription in prescriptions.reversed) {
            if (remaining == 0) {
              break;
            }
            final taken = remaining < prescription.repeat
                ? remaining
                : prescription.repeat;
            remaining -= taken;
            if (taken == prescription.repeat) {
              await templates.removePrescription(
                prescription.id,
                actor: actor,
                batchId: batchId,
              );
            } else {
              await templates._updatePrescription(
                prescription.id,
                _prescriptionDraftFromRecord(
                  prescription,
                  repeat: prescription.repeat - taken,
                ),
                actor: actor,
                batchId: batchId,
                exercisePolicy: _historicalFact,
              );
            }
          }
        default:
          break;
      }
    }

    for (final op in ops.whereType<AppendEntry>()) {
      final entryId = await templates._addExerciseDraft(
        template.id,
        TemplateExerciseDraft(exerciseId: op.exerciseId),
        actor: actor,
        batchId: batchId,
        exercisePolicy: _historicalFact,
      );
      templateExerciseIdByExerciseId.putIfAbsent(op.exerciseId, () => entryId);
      // `_addExerciseDraft` revives an archived Template Exercise for this
      // exercise rather than inserting a new one, and archiving an entry
      // (`removeExercise`) leaves its Prescriptions active. An appended entry
      // is exactly the Workout's blocks, so a revived entry's old
      // Prescriptions are archived first, in the same batch; otherwise the
      // Template would plan more sets than the Workout had and diverge again.
      final stale = await templates._activePrescriptionRows(entryId).get();
      for (final prescription in stale) {
        await templates.removePrescription(
          prescription.id,
          actor: actor,
          batchId: batchId,
        );
      }
      for (final block in op.blocks) {
        await templates._addPrescription(
          entryId,
          PrescriptionDraft(
            mode: PrescriptionMode.fixed,
            values: block.targets,
            repeat: block.repeat,
            restAfter: block.restAfter,
          ),
          actor: actor,
          batchId: batchId,
          exercisePolicy: _historicalFact,
        );
      }
    }

    for (final op in ops.whereType<WriteGroup>()) {
      final draft = TemplateGroupDraft(
        name: op.name,
        colorHex: op.colorHex,
        rounds: WriteGroup.rounds,
        orderedTemplateExerciseIds: [
          for (final exerciseId in op.memberExerciseIds)
            templateExerciseIdByExerciseId[exerciseId]!,
        ],
      );
      final groupId = op.groupId;
      if (groupId != null && groupsById.containsKey(groupId)) {
        await templates.updateTemplateGroup(
          groupId,
          draft,
          actor: actor,
          batchId: batchId,
        );
      } else {
        await templates.createTemplateGroup(
          template.id,
          draft,
          actor: actor,
          batchId: batchId,
        );
      }
    }
    // KeepGroup: membership unchanged, rounds kept; nothing to write.
  }

  Future<_ResolvedTemplateLink?> _resolveLinkedTemplate(
    String workoutId,
  ) async {
    final link = await _repositories.templateMaterialize.getByWorkoutId(
      workoutId,
    );
    if (link == null) {
      return null;
    }
    final template = await _repositories.workoutTemplates.getById(
      link.workoutTemplateId,
      includeArchived: false,
    );
    if (template == null) {
      return null;
    }
    return _ResolvedTemplateLink(link: link, template: template);
  }
}

final class _ResolvedTemplateLink {
  const _ResolvedTemplateLink({required this.link, required this.template});

  final TemplateLinkRecord link;
  final WorkoutTemplateRecord template;
}

/// Every merge write validates as a historical fact: a Workout logged before
/// its exercise's Exercise Type changed still merges, as it does on the
/// agent surface.
const _historicalFact = _WorkoutTemplateContentExercisePolicy.historicalFact;

int _byPositionThenId(PrescriptionRecord a, PrescriptionRecord b) {
  final byPosition = a.position.compareTo(b.position);
  return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
}

/// [prescription] with a new [repeat]; its mode, targets and rest are kept,
/// and its load is dropped (the per-row writer drops it too).
PrescriptionDraft _prescriptionDraftFromRecord(
  PrescriptionRecord prescription, {
  required int repeat,
}) {
  return PrescriptionDraft(
    mode: prescription.mode,
    values: withoutLoad(prescription.values),
    repeat: repeat,
    restAfter: prescription.restAfter,
  );
}

/// The merge's view of [record]: entries with their ids and positions,
/// Prescriptions with their ids, positions, modes, targets (load dropped),
/// repeats and rests, and groups in Template group position order (the
/// merge matches groups in list order) with members as exercise ids.
TemplateMergeSnapshot _templateMergeSnapshotFromRecord(
  WorkoutTemplateRecord record,
) {
  final exerciseIdByTemplateExerciseId = <String, String>{
    for (final exercise in record.exercises) exercise.id: exercise.exerciseId,
  };
  final groups = [...record.groups]..sort((a, b) {
      final byPosition = a.position.compareTo(b.position);
      return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
    });
  return TemplateMergeSnapshot(
    exercises: record.exercises.map((exercise) {
      return TemplateMergeEntry(
        entryId: exercise.id,
        exerciseId: exercise.exerciseId,
        exerciseName: exercise.exercise.name,
        position: exercise.position,
        prescriptions: exercise.prescriptions.map((prescription) {
          return TemplateMergePrescription(
            id: prescription.id,
            position: prescription.position,
            mode: prescription.mode == PrescriptionMode.fixed
                ? TemplateDivergencePrescriptionMode.fixed
                : TemplateDivergencePrescriptionMode.copyPrevious,
            targets: prescription.values,
            repeat: prescription.repeat,
            restAfter: prescription.restAfter,
          );
        }),
      );
    }),
    groups: groups.map((group) {
      return TemplateMergeGroup(
        id: group.id,
        name: group.name,
        colorHex: group.colorHex,
        rounds: group.rounds,
        memberExerciseIds: [
          for (final member in group.members)
            if (exerciseIdByTemplateExerciseId[member.templateExerciseId]
                case final exerciseId?)
              exerciseId,
        ],
      );
    }),
  );
}
