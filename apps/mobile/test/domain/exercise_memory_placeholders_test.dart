import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/domain/training/exercise_memory.dart';
import 'package:perennia/domain/training/training_dimensions.dart';

/// `PlannedSetValues.placeholders` marks only the values `plannedValuesFor`
/// made up: the Training Screen blanks those, and keeps a remembered `"0"`
/// (docs/designs/exercise-memory.md, Technical Plan section 3, step 2).
void main() {
  const dimensions = <DimensionId>[DimensionId.distance, DimensionId.reps];
  const block = PlannedBlock(targets: null, repeat: 1, restAfter: null);

  test('with no memory, reps and distance are placeholders', () {
    final planned = plannedValuesFor(
      blocks: const <PlannedBlock>[block],
      dimensions: dimensions,
      memory: RememberedSets.none,
    ).single;

    expect(planned.values.distance?.entered, '0');
    expect(planned.placeholders, <DimensionId>{
      DimensionId.distance,
      DimensionId.reps,
    });
  });

  test('a remembered 0 km is a real value, not a placeholder', () {
    final remembered = LoggedSet.fromValues(const <SetDimensionValue>[
      SetDimensionValue(
        dimension: DimensionId.distance,
        entered: '0',
        unit: TrainingUnit.kilometer,
      ),
      SetDimensionValue(
        dimension: DimensionId.reps,
        entered: '12',
        unit: TrainingUnit.repetition,
      ),
    ]);
    final planned = plannedValuesFor(
      blocks: const <PlannedBlock>[block],
      dimensions: dimensions,
      memory: RememberedSets(
        tier: MemoryTier.exercise,
        sourceWorkoutId: 'w1',
        sets: <LoggedSet>[remembered],
      ),
    ).single;

    expect(planned.values.distance?.entered, '0');
    expect(planned.placeholders, isEmpty);
  });
}
