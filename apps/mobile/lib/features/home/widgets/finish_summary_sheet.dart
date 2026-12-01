import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/training_repositories.dart';
import '../../../l10n/l10n.dart';
import '../../../theme/theme.dart';
import '../../../widgets/grouped_rows.dart';
import '../../progress/controllers/progress_controller.dart';
import '../../progress/widgets/new_best_row.dart';
import '../../template_divergence/repositories/template_divergence_feature_repository.dart';
import '../../template_divergence/widgets/template_divergence_diff_text.dart';
import '../controllers/home_controller.dart';
import '../repositories/home_repository.dart';
import 'copy_workout_summary.dart';
import 'workout_duration.dart';

/// How long the Copy row reads "Copied" before its label returns.
const _copiedFeedbackDuration = Duration(seconds: 2);

/// Opens the Finish summary over the screen that finished the Workout, and
/// completes when it closes, however it closes.
///
/// The drag handle keeps a swipe-down working when the body scrolls at 2x
/// text, where a drag on the body moves the scroll view rather than the sheet.
///
/// A tap on the scrim does not close it. The Finish button sits above the
/// rising sheet, so the second tap of a double tap on Finish lands on the
/// scrim, and closing there would pop the Workout screen before the user saw
/// the New Bests or the Update button. Done, a swipe-down and Back all close it.
Future<void> showFinishSummarySheet(
  BuildContext context, {
  required String workoutId,
  required TemplateDivergenceSummary? divergenceSummary,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    showDragHandle: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.9,
    ),
    builder: (_) => FinishSummarySheet(
      workoutId: workoutId,
      divergenceSummary: divergenceSummary,
    ),
  );
}

/// What the Workout came to: its facts, its New Bests, the offer to update
/// its saved workout when it drifted, Copy summary and Done. It reports and offers,
/// with no dialog, message or celebration.
class FinishSummarySheet extends ConsumerStatefulWidget {
  const FinishSummarySheet({
    super.key,
    required this.workoutId,
    required this.divergenceSummary,
  });

  static const sheetKey = Key('finish-summary.sheet');
  static const templateChangesKey = Key('finish-summary.template-changes');
  static const updateTemplateKey = Key('finish-summary.update-template');
  static const copySummaryKey = Key('finish-summary.copy-summary');
  static const doneKey = Key('finish-summary.done');

  final String workoutId;

  /// Read before the Workout finished, by the caller. Null when the Workout
  /// has no live Template Link.
  final TemplateDivergenceSummary? divergenceSummary;

  @override
  ConsumerState<FinishSummarySheet> createState() => _FinishSummarySheetState();
}

enum _UpdateOutcome { updated, failed }

class _FinishSummarySheetState extends ConsumerState<FinishSummarySheet> {
  // A guard, not display state: the row keeps its label while the write runs.
  bool _updating = false;
  _UpdateOutcome? _updateOutcome;
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _updateTemplate() async {
    if (_updating) {
      return;
    }
    _updating = true;
    _UpdateOutcome outcome;
    try {
      final result = await ref
          .read(templateDivergenceFeatureRepositoryProvider)
          .updateTemplateFromWorkout(widget.workoutId);
      // Null means the template is gone.
      outcome = result == null ? _UpdateOutcome.failed : _UpdateOutcome.updated;
    } catch (_) {
      // Reported by the row's failure text, which the user can tap to retry.
      outcome = _UpdateOutcome.failed;
    }
    _updating = false;
    if (!mounted) {
      return;
    }
    setState(() => _updateOutcome = outcome);
  }

  Future<void> _copySummary() async {
    await copyWorkoutSummary(
      ref.read(homeControllerProvider.notifier),
      widget.workoutId,
    );
    if (!mounted) {
      return;
    }
    _copiedTimer?.cancel();
    setState(() {
      _copied = true;
    });
    _copiedTimer = Timer(_copiedFeedbackDuration, () {
      setState(() {
        _copied = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final summary = ref.watch(workoutSummaryProvider(widget.workoutId)).value;
    final divergence = widget.divergenceSummary;

    return SafeArea(
      key: FinishSummarySheet.sheetKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppDimens.base,
          0,
          AppDimens.base,
          AppDimens.base,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summary != null) ...[
              Text(
                summary.templateName ?? l10n.workoutTitle,
                style: context.textStyles.h1,
              ),
              const SizedBox(height: AppDimens.dense / 2),
              Text(
                l10n.finishSummaryFacts(
                  formatWorkoutDuration(l10n, summary.duration),
                  l10n.workoutPerformedSetsOfTotal(
                    summary.performedSetCount,
                    summary.setCount,
                  ),
                  summary.workoutExercises.length,
                ),
                style: context.textStyles.body.copyWith(
                  color: context.colors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: AppDimens.base),
              _NewBestsSection(summary: summary),
              if (divergence != null && divergence.hasDivergence) ...[
                const SizedBox(height: AppDimens.base),
                _TemplateChangesSection(
                  lines: templateDivergenceLines(divergence.divergence, l10n),
                  outcome: _updateOutcome,
                  onUpdate: _updateTemplate,
                ),
              ],
              const SizedBox(height: AppDimens.base),
              GroupedRows(
                children: [
                  _ActionRow(
                    inkKey: FinishSummarySheet.copySummaryKey,
                    label: _copied
                        ? l10n.finishSummaryCopied
                        : l10n.finishSummaryCopy,
                    onTap: _copySummary,
                  ),
                ],
              ),
              const SizedBox(height: AppDimens.base),
            ],
            FilledButton(
              key: FinishSummarySheet.doneKey,
              style: saveButtonStyle(context),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.finishSummaryDone),
            ),
          ],
        ),
      ),
    );
  }
}

/// The section always shows its header and at least one 48 dp row, because
/// the New Bests read covers each exercise's whole history and can take a
/// moment: the sheet doesn't jump when it returns.
class _NewBestsSection extends ConsumerWidget {
  const _NewBestsSection({required this.summary});

  final HomeWorkoutSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final day = workoutLocalDate(summary);
    final bests = ref.watch(progressNewBestsBetweenProvider((day, day))).value;
    final settings = ref.watch(progressSettingsProvider);

    final namesByExerciseId = <String, String>{
      for (final exercise in summary.workoutExercises)
        exercise.exerciseId: exercise.name,
    };
    final rows = bests == null || settings == null
        ? null
        : <ProgressNewBestRow>[
            for (final best in bests)
              if (best.workoutId == summary.id)
                if (namesByExerciseId[best.exerciseId] case final name?)
                  ProgressNewBestRow(best: best, exerciseName: name),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(text: l10n.finishSummaryNewBests),
        if (rows == null)
          const _NewBestsNote(text: '—')
        else if (rows.isEmpty)
          _NewBestsNote(text: l10n.finishSummaryNoNewBests)
        else
          for (final row in rows)
            NewBestRow(row: row, unitSystem: settings!.unitSystem),
      ],
    );
  }
}

/// The New Bests section's one row when it has none to list.
class _NewBestsNote extends StatelessWidget {
  const _NewBestsNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppDimens.touchTarget),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text,
          style: context.textStyles.body.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// The offer to update the linked saved workout: a section label, the changes
/// one per line, and an outlined button under them.
///
/// A button, not a row of the grouped list. As a list row in the primary text
/// colour, `Update "Monday — Upper + Arms"` over its change lines read as a
/// summary of what changed, and users didn't see that it was the update
/// offer. The label says "saved workout", the UI word for a Workout Template,
/// because the template's name is already the sheet's title.
class _TemplateChangesSection extends StatelessWidget {
  const _TemplateChangesSection({
    required this.lines,
    required this.outcome,
    required this.onUpdate,
  });

  final List<String> lines;
  final _UpdateOutcome? outcome;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: FinishSummarySheet.templateChangesKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(text: l10n.finishSummaryChanges),
        const SizedBox(height: AppDimens.dense / 2),
        for (final line in lines)
          Text(
            line,
            style: context.textStyles.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        const SizedBox(height: AppDimens.dense),
        OutlinedButton(
          key: FinishSummarySheet.updateTemplateKey,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(AppDimens.touchTarget),
          ),
          // Disabled once updated: the label then reports the update.
          onPressed: outcome == _UpdateOutcome.updated ? null : onUpdate,
          child: Text(switch (outcome) {
            _UpdateOutcome.updated => l10n.finishSummaryUpdated,
            _UpdateOutcome.failed => l10n.finishSummaryUpdateFailed,
            null => l10n.finishSummaryUpdate,
          }),
        ),
      ],
    );
  }
}

/// A tappable row of the sheet's grouped list.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.inkKey,
    required this.label,
    required this.onTap,
  });

  final Key inkKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        key: inkKey,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppDimens.touchTarget),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.base,
                vertical: AppDimens.dense / 2,
              ),
              child: Text(
                label,
                style: context.textStyles.body.copyWith(
                  color: context.colors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
