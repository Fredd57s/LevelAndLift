import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/presentation/create_quest_screen.dart';

class _TemplatesRepository extends TrainingRepository {
  final requests = <Map<String, dynamic>>[];
  String? selectedId;

  @override
  Future<List<Map<String, dynamic>>> templates() async => [
    {
      'id': 'template-1',
      'title': 'Piernas',
      'version': 3,
      'exercises': [
        {'name': 'Sentadilla libre', 'sets': 3, 'reps': 8, 'weightKg': 0},
      ],
    },
  ];

  @override
  Future<void> scheduleTemplate(String id, Map<String, dynamic> body) async {
    selectedId = id;
    requests.add(Map.of(body));
    if (requests.length == 1) {
      throw const TrainingApiException('Reintenta la planificación');
    }
  }
}

void main() {
  testWidgets('usar plantilla conserva su versión y la clave al reintentar', (
    tester,
  ) async {
    final repository = _TemplatesRepository();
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
    await tester.tap(find.text('Usar plantilla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Piernas'));
    await tester.pumpAndSettle();

    final create = find.text('Crear planificación').hitTestable();
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.scrollUntilVisible(
        create,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(create);
      await tester.pumpAndSettle();
    }
    expect(repository.selectedId, 'template-1');
    expect(repository.requests, hasLength(2));
    expect(repository.requests.last, repository.requests.first);
    expect(repository.requests.first['version'], 3);
    expect(repository.requests.first['dates'], hasLength(1));
  });
}
