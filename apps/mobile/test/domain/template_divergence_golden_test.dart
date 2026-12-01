import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/domain/training/template_divergence.dart';
import 'package:perennia/domain/training/training_dimensions.dart';

void main() {
  group('Template divergence + Update merge', () {
    test('matches the shared plan-divergence golden vectors', () async {
      final vector = jsonDecode(
        await _vectorFile('m34-plan-divergence.json').readAsString(),
      ) as Map<String, Object?>;
      expect(vector['domain'], 'plan-divergence');
      expect(templateDivergenceGoldenSchemaVersion, 2);
      expect(vector['schemaVersion'], templateDivergenceGoldenSchemaVersion);
      expect(vector['schema'], 'm34-plan-divergence.schema.json');

      final cases = vector['cases']! as List<Object?>;
      expect(cases, isNotEmpty);
      for (final caseObject in cases) {
        final caseData = caseObject! as Map<String, Object?>;
        final reason = caseData['name']! as String;
        final comparison = mergeStructureIntoTemplate(
          _templateFrom(caseData['template']! as Map<String, Object?>),
          _workoutFrom(caseData['workout']! as Map<String, Object?>),
        );
        final expected = caseData['expected']! as Map<String, Object?>;

        expect(
          _divergenceToJson(comparison.divergence),
          expected['divergence'],
          reason: reason,
        );
        expect(
          _mergePlanToJson(comparison.mergePlan),
          expected['mergePlan'],
          reason: reason,
        );
      }
    });

    test(
        'a Template materialized and performed unchanged is zero divergence, '
        'including copy-previous and memory loads', () {
      final template = TemplateMergeSnapshot(
        exercises: [
          TemplateMergeEntry(
            entryId: 'entry-squat',
            exerciseId: 'exercise-squat',
            exerciseName: 'Squat',
            position: 0,
            prescriptions: [
              TemplateMergePrescription(
                id: 'rx-squat',
                position: 0,
                mode: TemplateDivergencePrescriptionMode.copyPrevious,
                targets: LoggedSet.completion(),
                repeat: 2,
                restAfter: const Duration(seconds: 120),
              ),
            ],
          ),
        ],
        groups: const [],
      );
      final workout = WorkoutStructure(
        exercises: [
          WorkoutStructureExercise(
            exerciseId: 'exercise-squat',
            exerciseName: 'Squat',
            sets: [
              WorkoutStructureSet(
                values: _values(load: '80', reps: '5'),
                plannedRestAfter: const Duration(seconds: 120),
              ),
              WorkoutStructureSet(
                values: _values(load: '85', reps: '4'),
                plannedRestAfter: null,
              ),
            ],
          ),
        ],
        groups: const [],
      );

      final comparison = mergeStructureIntoTemplate(template, workout);

      expect(comparison.divergence.hasDivergence, isFalse);
      expect(comparison.mergePlan.ops, isEmpty);
    });

    test('a Prescription built from a stored load drops it', () {
      final prescription = TemplateMergePrescription(
        id: 'rx-bench',
        position: 0,
        mode: TemplateDivergencePrescriptionMode.fixed,
        targets: _values(load: '100', reps: '5'),
        repeat: 3,
        restAfter: null,
      );

      expect(prescription.targets, _values(reps: '5'));
    });

    test('an appended entry never carries a load', () {
      final comparison = mergeStructureIntoTemplate(
        TemplateMergeSnapshot(exercises: const [], groups: const []),
        WorkoutStructure(
          exercises: [
            WorkoutStructureExercise(
              exerciseId: 'exercise-carry',
              exerciseName: 'Farmer Carry',
              sets: [
                WorkoutStructureSet(
                  values: _values(load: '40'),
                  plannedRestAfter: null,
                ),
                WorkoutStructureSet(
                  values: _values(load: '50'),
                  plannedRestAfter: null,
                ),
              ],
            ),
          ],
          groups: const [],
        ),
      );

      final append = comparison.mergePlan.ops.single as AppendEntry;
      expect(append.blocks, hasLength(1));
      expect(append.blocks.single.targets, LoggedSet.completion());
      expect(append.blocks.single.repeat, 2);
    });
  });
}

LoggedSet _values({String? load, String? reps}) {
  return LoggedSet.fromValues([
    if (load != null)
      SetDimensionValue(
        dimension: DimensionId.load,
        entered: load,
        unit: TrainingUnit.kilogram,
      ),
    if (reps != null)
      SetDimensionValue(
        dimension: DimensionId.reps,
        entered: reps,
        unit: TrainingUnit.repetition,
      ),
  ]);
}

Duration? _seconds(Object? raw) {
  return raw == null ? null : Duration(seconds: raw as int);
}

TemplateMergeSnapshot _templateFrom(Map<String, Object?> raw) {
  return TemplateMergeSnapshot(
    exercises: (raw['exercises']! as List<Object?>).map((entryObject) {
      final entry = entryObject! as Map<String, Object?>;
      return TemplateMergeEntry(
        entryId: entry['entryId']! as String,
        exerciseId: entry['exerciseId']! as String,
        exerciseName: entry['exerciseName']! as String,
        position: entry['position']! as int,
        prescriptions: (entry['prescriptions']! as List<Object?>).map((raw) {
          final prescription = raw! as Map<String, Object?>;
          return TemplateMergePrescription(
            id: prescription['id']! as String,
            position: prescription['position']! as int,
            mode: _modeFrom(prescription['mode']! as String),
            targets: _loggedSetFrom(
              prescription['targets']! as Map<String, Object?>,
            ),
            repeat: prescription['repeat']! as int,
            restAfter: _seconds(prescription['restAfterSeconds']),
          );
        }),
      );
    }),
    groups: (raw['groups']! as List<Object?>).map((groupObject) {
      final group = groupObject! as Map<String, Object?>;
      return TemplateMergeGroup(
        id: group['id']! as String,
        name: group['name']! as String,
        colorHex: group['colorHex']! as String,
        rounds: group['rounds']! as int,
        memberExerciseIds:
            (group['memberExerciseIds']! as List<Object?>).cast<String>(),
      );
    }),
  );
}

WorkoutStructure _workoutFrom(Map<String, Object?> raw) {
  return WorkoutStructure(
    exercises: (raw['exercises']! as List<Object?>).map((exerciseObject) {
      final exercise = exerciseObject! as Map<String, Object?>;
      return WorkoutStructureExercise(
        exerciseId: exercise['exerciseId']! as String,
        exerciseName: exercise['exerciseName']! as String,
        sets: (exercise['sets']! as List<Object?>).map((setObject) {
          final set = setObject! as Map<String, Object?>;
          return WorkoutStructureSet(
            values: _loggedSetFrom(set['values']! as Map<String, Object?>),
            plannedRestAfter: _seconds(set['plannedRestAfterSeconds']),
          );
        }),
      );
    }),
    groups: (raw['groups']! as List<Object?>).map((groupObject) {
      final group = groupObject! as Map<String, Object?>;
      return WorkoutStructureGroup(
        name: group['name']! as String,
        colorHex: group['colorHex']! as String,
        memberExerciseIds:
            (group['memberExerciseIds']! as List<Object?>).cast<String>(),
      );
    }),
  );
}

TemplateDivergencePrescriptionMode _modeFrom(String raw) {
  return switch (raw) {
    'fixed' => TemplateDivergencePrescriptionMode.fixed,
    'copyPrevious' => TemplateDivergencePrescriptionMode.copyPrevious,
    _ => throw StateError('Unsupported Prescription mode: $raw.'),
  };
}

LoggedSet _loggedSetFrom(Map<String, Object?> raw) {
  if (raw.isEmpty) {
    return LoggedSet.completion();
  }
  return LoggedSet.fromValues(
    raw.entries.map((entry) {
      final value = entry.value! as Map<String, Object?>;
      return SetDimensionValue(
        dimension: DimensionId.values.byName(entry.key),
        entered: value['entered']! as String,
        unit: TrainingUnit.values.byName(value['unit']! as String),
      );
    }),
  );
}

Map<String, Object?> _divergenceToJson(TemplateDivergenceResult result) {
  return <String, Object?>{
    'addedExercises': result.addedExercises.map(_exerciseRefToJson).toList(),
    'removedExercises':
        result.removedExercises.map(_exerciseRefToJson).toList(),
    'changedExercises':
        result.changedExercises.map(_exerciseRefToJson).toList(),
    'groupsChanged': result.groupsChanged,
  };
}

Map<String, Object?> _exerciseRefToJson(TemplateDivergenceExerciseRef ref) {
  return <String, Object?>{
    'exerciseId': ref.exerciseId,
    'exerciseName': ref.exerciseName,
  };
}

List<Map<String, Object?>> _mergePlanToJson(TemplateMergePlan plan) {
  return [
    for (final op in plan.ops)
      switch (op) {
        GrowRepeat() => <String, Object?>{
            'op': 'growRepeat',
            'entryId': op.entryId,
            'prescriptionId': op.prescriptionId,
            'n': op.n,
          },
        ShrinkFromEnd() => <String, Object?>{
            'op': 'shrinkFromEnd',
            'entryId': op.entryId,
            'n': op.n,
          },
        RemoveEntry() => <String, Object?>{
            'op': 'removeEntry',
            'entryId': op.entryId,
          },
        AppendEntry() => <String, Object?>{
            'op': 'appendEntry',
            'exerciseId': op.exerciseId,
            'blocks': [
              for (final block in op.blocks)
                <String, Object?>{
                  'targets': _loggedSetToJson(block.targets),
                  'repeat': block.repeat,
                  'restAfterSeconds': block.restAfter?.inSeconds,
                },
            ],
          },
        KeepGroup() => <String, Object?>{
            'op': 'keepGroup',
            'groupId': op.groupId,
          },
        WriteGroup() => <String, Object?>{
            'op': 'writeGroup',
            'groupId': op.groupId,
            'memberExerciseIds': op.memberExerciseIds,
            'name': op.name,
            'colorHex': op.colorHex,
          },
        DissolveGroup() => <String, Object?>{
            'op': 'dissolveGroup',
            'groupId': op.groupId,
          },
      },
  ];
}

Map<String, Object?> _loggedSetToJson(LoggedSet values) {
  return <String, Object?>{
    for (final dimension in DimensionId.values)
      if (values.valueFor(dimension) case final value?)
        dimension.name: <String, Object?>{
          'entered': value.entered,
          'unit': value.unit.name,
        },
  };
}

File _vectorFile(String name) {
  var directory = Directory.current;
  for (var depth = 0; depth < 6; depth += 1) {
    final candidate = File(
      '${directory.path}${Platform.pathSeparator}packages'
      '${Platform.pathSeparator}golden-vectors'
      '${Platform.pathSeparator}vectors'
      '${Platform.pathSeparator}$name',
    );
    if (candidate.existsSync()) {
      return candidate;
    }
    directory = directory.parent;
  }
  throw StateError('Golden vector not found: $name.');
}
