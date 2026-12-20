import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/presentation/create_quest_screen.dart';

class _DraftRepository extends TrainingRepository {
  int attempts = 0;
  final scheduled = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> routineDraft(
    Map<String, dynamic> preferences,
  ) async {
    attempts++;
    if (attempts == 1) throw const TrainingApiException('Borrador inválido');
    return {
      'title': 'Rutina sugerida',
      'weekdays': [1, 3],
      'exercises': [
        {
          'catalogId': 'd3439c8f-6f4b-4640-8b1d-240779690002',
          'name': 'Sentadilla libre',
          'sets': 2,
          'reps': 8,
          'weightKg': 0,
        },
      ],
    };
  }

  @override
  Future<void> schedule(Map<String, dynamic> body) async => scheduled.add(body);
}

void main() {
  testWidgets('reintenta, permite editar y programa solo al confirmar', (
    tester,
  ) async {
    final repository = _DraftRepository();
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
              child: const Text('Abrir planificación'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir planificación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generar rutina con IA'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Generar borrador').hitTestable(),
      180,
    );
    await tester.tap(find.text('Generar borrador'));
    await tester.pumpAndSettle();
    expect(repository.scheduled, isEmpty);
    expect(find.text('Borrador inválido'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Reintentar').hitTestable(), 160);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(repository.scheduled, isEmpty);
    expect(find.text('Varias fechas'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Rutina revisada');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    final confirm = find.text('Confirmar y programar').hitTestable();
    await tester.scrollUntilVisible(
      confirm,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(repository.attempts, 2);
    expect(repository.scheduled.single['title'], 'Rutina revisada');
    expect(repository.scheduled.single['dates'], hasLength(2));
    expect(repository.scheduled.single['requestKey'], isNotEmpty);
  });
}
