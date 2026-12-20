import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/presentation/create_quest_screen.dart';

class _CatalogRepository extends TrainingRepository {
  static const exerciseId = 'd3439c8f-6f4b-4640-8b1d-240779690011';
  String? lastQuery;
  Map<String, dynamic>? plan;

  @override
  Future<List<ExerciseCatalogItem>> searchExercises({
    required String query,
    String? muscleGroup,
    String? equipment,
    String? type,
  }) async {
    lastQuery = query;
    return [
      ExerciseCatalogItem.fromJson({
        'id': exerciseId,
        'name': 'Curl de bíceps',
        'muscleGroup': 'ARMS',
        'equipment': 'DUMBBELLS',
        'type': 'STRENGTH',
        'custom': false,
      }),
    ];
  }

  @override
  Future<void> schedule(Map<String, dynamic> body) async {
    plan = body;
  }
}

void main() {
  testWidgets('planificación busca y guarda la referencia del catálogo', (
    tester,
  ) async {
    final repository = _CatalogRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => CreateQuestScreen(repository: repository),
                ),
              ),
              child: const Text('Nueva rutina'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Nueva rutina'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Día de brazos');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    final openCatalog = find.text('Buscar en el catálogo');
    await tester.scrollUntilVisible(
      openCatalog,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(openCatalog);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'biceps');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(repository.lastQuery, 'biceps');
    await tester.tap(find.text('Curl de bíceps'));
    await tester.pumpAndSettle();
    final save = find.text('Crear planificación').hitTestable();
    await tester.scrollUntilVisible(
      save,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    final exercise = (repository.plan!['exercises'] as List).single as Map;
    expect(exercise['name'], 'Curl de bíceps');
    expect(exercise['catalogId'], _CatalogRepository.exerciseId);
  });
}
