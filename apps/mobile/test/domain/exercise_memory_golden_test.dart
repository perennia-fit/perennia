import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/domain/training/exercise_memory.dart';
import 'package:perennia/domain/training/training_dimensions.dart';

// The server runs the same file (apps/server/test/exercise-memory.golden.test.mjs),
// so an agent materialize and an app materialize remember the same Sets.
void main() {
  group('Exercise Memory', () {
    test('matches the shared m45 exercise-memory golden vectors', () async {
      final vector = jsonDecode(
        await _vectorFile('m45-exercise-memory.json').readAsString(),
      ) as Map<String, Object?>;
      expect(vector['name'], 'm45-exercise-memory');
      expect(vector['domain'], 'exercise-memory');
      expect(vector['schemaVersion'], exerciseMemoryGoldenSchemaVersion);
      expect(exerciseMemoryGoldenSchemaVersion, 1);
      expect(vector['schema'], 'm45-exercise-memory.schema.json');

      final cases = vector['cases']! as List<Object?>;
      expect(cases, isNotEmpty);
      for (final caseObject in cases) {
        final caseData = caseObject! as Map<String, Object?>;
        final reason = caseData['name']! as String;
        final input = caseData['input']! as Map<String, Object?>;
        final exercise = input['exercise']! as Map<String, Object?>;
        final dimensions = (exercise['dimensions']! as List<Object?>)
            .map((raw) => DimensionId.values.byName(raw! as String))
            .toList(growable: false);

        final memory = rememberSets(
          current: _currentFrom(input['current']! as Map<String, Object?>),
          dimensions: dimensions,
          workouts: (input['workouts']! as List<Object?>)
              .map((raw) => _workoutFrom(raw! as Map<String, Object?>)),
          sets: (input['sets']! as List<Object?>)
              .map((raw) => _setFrom(raw! as Map<String, Object?>)),
        );
        final planned = plannedValuesFor(
          blocks: (input['blocks']! as List<Object?>)
              .map((raw) => _blockFrom(raw! as Map<String, Object?>))
              .toList(growable: false),
          dimensions: dimensions,
          memory: memory,
          firstOrdinal: input['firstOrdinal']! as int,
        );

        expect(
          <String, Object?>{
            'rememberedSets': <String, Object?>{
              'tier': memory.tier.name,
              'sourceWorkoutId': memory.sourceWorkoutId,
              'sets': memory.sets.map(_loggedSetToJson).toList(),
            },
            'plannedSetValues': planned
                .map(
                  (set) => <String, Object?>{
                    'values': _loggedSetToJson(set.values),
                    'restAfterSeconds': set.restAfter?.inSeconds,
                  },
                )
                .toList(),
          },
          caseData['expected'],
          reason: reason,
        );
      }
    });

    test('rejects a Set Ordinal below 1', () {
      expect(
        () => plannedValuesFor(
          blocks: const <PlannedBlock>[],
          dimensions: const <DimensionId>[],
          memory: RememberedSets.none,
          firstOrdinal: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}

MemoryWorkoutRef _currentFrom(Map<String, Object?> raw) {
  return MemoryWorkoutRef(
    id: raw['id'] as String?,
    startedAt: DateTime.parse(raw['startedAt']! as String),
    workoutTemplateId: raw['workoutTemplateId'] as String?,
  );
}

MemoryCandidateWorkout _workoutFrom(Map<String, Object?> raw) {
  return MemoryCandidateWorkout(
    id: raw['id']! as String,
    startedAt: DateTime.parse(raw['startedAt']! as String),
    deleted: raw['deleted']! as bool,
    workoutTemplateId: raw['workoutTemplateId'] as String?,
  );
}

// A Set's `side` is deliberately not read: memory pairs without regard to it.
MemoryCandidateSet _setFrom(Map<String, Object?> raw) {
  return MemoryCandidateSet(
    id: raw['id']! as String,
    workoutId: raw['workoutId']! as String,
    position: raw['position']! as int,
    deleted: raw['deleted']! as bool,
    completed: raw['completed']! as bool,
    values: _loggedSetFrom(raw['values']! as Map<String, Object?>),
  );
}

PlannedBlock _blockFrom(Map<String, Object?> raw) {
  final targets = raw['targets'] as Map<String, Object?>?;
  final restSeconds = raw['restAfterSeconds'] as int?;
  return PlannedBlock(
    targets: targets == null ? null : _loggedSetFrom(targets),
    repeat: raw['repeat']! as int,
    restAfter: restSeconds == null ? null : Duration(seconds: restSeconds),
  );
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
