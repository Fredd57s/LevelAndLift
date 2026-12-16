
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/presentation/quest_provider.dart';
import 'package:level_and_lift_app/features/quests/presentation/exercise_execution_dialog.dart';

class RecordingRepository extends TrainingRepository {
  bool fail = false;
  int reads = 0;
  @override
  Future<List<Map<String, dynamic>>> list() async {
    reads++;
    return [];
  }

  @override
  Future<void> record(
    String quest,
    String exercise,
    Map<String, dynamic> values,
  ) async {
    if (fail) throw Exception('No se pudo guardar');
  }
}

void main() {
  final exercise = <String, dynamic>{
    'id': 'e',
    'name': 'Sentadilla',
    'targetSets': 3,
    'targetReps': 10,
    'targetWeightKg': 20,
    'completedSets': 0,
    'completedReps': 0,
    'completedWeightKg': 0,
  };
  test('Guardar actualiza el ejercicio sin recargar la lista y libera el estado tras error', () async {
    final repo = RecordingRepository();
    final state = QuestProvider(repo);
    final e = Map<String, dynamic>.from(exercise);
    final q = <String, dynamic>{'questId': 'q', 'status': 'PENDING'};
    await state.record(q, e, {'sets': 2, 'reps': 10, 'weightKg': 20});
    expect(e['completedSets'], 2);
    expect(repo.reads, 0);
    expect(state.saving, isEmpty);
    repo.fail = true;
    await expectLater(
      state.record(q, e, {'sets': 3, 'reps': 10, 'weightKg': 20}),
      throwsException,
    );
    expect(state.saving, isEmpty);
    expect(e['completedSets'], 2);
    state.dispose();
  });
  testWidgets(
    'El formulario conserva los datos tras error y permite reintentar',
    (tester) async {
      var fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ExerciseExecutionDialog(
                    exercise: exercise,
                    save: (values) async {
                      if (fail) throw Exception('Servidor no disponible');
                    },
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), '3');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Servidor no disponible'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Guardando…'), findsNothing);
      fail = false;
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Cerrar el diálogo no dispone los controladores durante su animación',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ExerciseExecutionDialog(
                    exercise: exercise,
                    save: (_) async {},
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
