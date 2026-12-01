import 'package:flutter/widgets.dart';

import '../../../domain/training/training_dimensions.dart';
import '../../../l10n/l10n.dart';
import '../repositories/workout_template_feature_repository.dart';

/// One Prescription as a single line, such as "3 × 8 reps",
/// "3 × 8 reps · 60 sec, Rest after 90 sec" or "3 sets".
///
/// The summary never shows load: a Workout Template plans sets and targets,
/// and the load comes from Exercise Memory when the Template is started
/// (docs/designs/exercise-memory.md, item 11). A load still stored on an old
/// row is ignored here like everywhere else that reads a Prescription.
///
/// Shared by the Template editor and the Routines preview so a Prescription
/// reads the same wherever it is shown; a change to the format changes both.
String prescriptionSummary(
  BuildContext context,
  TemplateExerciseDetail exercise,
  PrescriptionDetail prescription,
) {
  final l10n = context.l10n;
  final targets = prescription.mode == TemplatePrescriptionMode.copyPrevious
      ? const <String>[]
      : exercise.type.dimensions
          .where((dimension) => dimension != DimensionId.load)
          .map((dimension) {
            final value = prescription.values.valueFor(dimension);
            if (value == null) {
              return '';
            }
            if (dimension == DimensionId.reps) {
              return l10n.prescriptionSummaryReps(value.entered);
            }
            return '${value.entered} '
                '${trainingUnitLabel(context, value.unit)}';
          })
          .where((segment) => segment.isNotEmpty)
          .toList(growable: false);
  final buffer = StringBuffer(
    targets.isEmpty
        ? l10n.prescriptionSummarySets(prescription.repeat)
        : '${prescription.repeat} × ${targets.join(' · ')}',
  );
  if (prescription.mode == TemplatePrescriptionMode.copyPrevious) {
    buffer.write(' · ${l10n.workoutTemplatePrescriptionCopyPreviousSummary}');
  }
  if (prescription.restAfter != null) {
    buffer.write(
      ', ${l10n.workoutTemplatePrescriptionRestAfter} '
      '${prescription.restAfter!.inSeconds} '
      '${l10n.workoutTemplatePrescriptionSeconds}',
    );
  }
  return buffer.toString();
}

/// The short label a Training Unit is written with after a value ("kg").
///
/// The Training Screen keeps its own copy of this mapping
/// (`_unitShortLabel` in training_screen.dart); a new Training Unit or a
/// changed label has to land in both until they are merged.
String trainingUnitLabel(BuildContext context, TrainingUnit unit) {
  final l10n = context.l10n;
  return switch (unit) {
    TrainingUnit.kilogram => l10n.trainingUnitKilogram,
    TrainingUnit.pound => l10n.trainingUnitPound,
    TrainingUnit.repetition => l10n.trainingUnitRepetition,
    TrainingUnit.second => l10n.trainingUnitSecond,
    TrainingUnit.kilometer => l10n.trainingUnitKilometer,
    TrainingUnit.mile => l10n.trainingUnitMile,
  };
}
