import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/domain/training_calendar.dart';
import 'package:level_and_lift_app/features/quests/presentation/create_quest_screen.dart';
import 'package:level_and_lift_app/features/quests/presentation/quests_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/rpg_provider.dart';
import 'package:provider/provider.dart';

class _MissionRepository extends TrainingRepository {
  bool savedOnServer = false;
  bool closed = false;
  bool simulateTimeout = true;
  Map<String, dynamic>? scheduled;
  Map<String, dynamic>? changed;

  @override
  Future<List<Map<String, dynamic>>> list() async => [
    for (final (id, title, date) in [
      ('today', 'Rutina de hoy', trainingToday()),
      ('future', 'Rutina futura', DateUtils.addDaysToDate(trainingToday(), 1)),
    ])
      {
        'questId': id,
        'title': title,
        'scheduledDate': trainingDateKey(date),
        'status': id == 'today' && closed ? 'COMPLETED' : 'PENDING',
        'exercises': [
          {
            'id': id,
            'name': 'Sentadilla',
            'targetSets': 2,
            'targetReps': 8,
            'targetWeightKg': 0,
            'completedSets': id == 'today' && savedOnServer ? 2 : 0,
            'completedReps': id == 'today' && savedOnServer ? 8 : 0,
            'completedWeightKg': 0,
          },
        ],
      },
  ];

  @override
  Future<void> record(
    String quest,
    String exercise,
    Map<String, dynamic> values,
  ) async {
    savedOnServer = true;
    if (simulateTimeout) {
      throw const TrainingApiException('La respuesta tardó demasiado.');
    }
  }

  @override
  Future<void> complete(String id) async => closed = true;

  @override
  Future<void> schedule(Map<String, dynamic> body) async => scheduled = body;

  @override
  Future<void> change(Map<String, dynamic> body) async => changed = body;
}

void main() {
  test(
    'el calendario usa la fecha ecuatoriana y la semana del planificador',
    () {
      expect(
        trainingToday(DateTime.utc(2026, 12, 21, 3)),
        DateTime(2026, 12, 20),
      );
      expect(lastTrainingDate(DateTime(2028, 2, 29)), DateTime(2029, 2, 28));
      expect(
        recurringSessionCount(DateTime(2026, 12, 23), DateTime(2027, 1, 10), {
          1,
          3,
        }, 2),
        3,
      );
    },
  );

  testWidgets(
    'bloquea la ejecución futura y consulta lo guardado tras una espera',
    (tester) async {
      final repository = _MissionRepository();
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => RpgProvider(),
          child: MaterialApp(home: QuestsScreen(repository: repository)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rutina futura'));
      await tester.pumpAndSettle();
      expect(
        find.text('Podrás registrar ejercicios desde la fecha programada.'),
        findsOneWidget,
      );
      final future = find.widgetWithText(ListTile, 'Sentadilla');
      expect(tester.widget<ListTile>(future).onTap, isNull);
      expect(find.text('Completar misión'), findsNothing);
      await tester.tap(find.text('Rutina futura'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rutina de hoy'));
      await tester.pumpAndSettle();
      final close = find.widgetWithText(FilledButton, 'Completar misión');
      expect(tester.widget<FilledButton>(close).onPressed, isNull);
      await tester.tap(find.text('Sentadilla'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '2');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Consultar guardado'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado: 2 × 8 · 0 kg'), findsOneWidget);
      await tester.tap(find.text('Cancelar').hitTestable());
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(close).onPressed, isNotNull);
      await tester.tap(close.hitTestable());
      await tester.pumpAndSettle();
      expect(repository.closed, isTrue);
      expect(find.text('Rutina de hoy'), findsNothing);
    },
  );

  testWidgets(
    'pide confirmación antes de editar y conserva los objetivos intactos',
    (tester) async {
      final repository = _MissionRepository();
      final quest = (await repository.list()).first;
      await tester.pumpWidget(
        MaterialApp(
          home: CreateQuestScreen(repository: repository, initialQuest: quest),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Nuevo nombre');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      final save = find.text('Guardar cambios').hitTestable();
      await tester.scrollUntilVisible(
        save,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repository.changed, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirmar'));
      await tester.pumpAndSettle();
      expect(repository.changed?['title'], 'Nuevo nombre');
      expect(repository.changed?.containsKey('exercises'), isFalse);
    },
  );

  testWidgets(
    'muestra las sesiones previstas y envía una planificación recurrente',
    (tester) async {
      final repository = _MissionRepository();
      await tester.pumpWidget(
        MaterialApp(home: CreateQuestScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Rutina semanal',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.tap(find.text('Un día'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repetir por semana').last);
      await tester.pumpAndSettle();
      final preview = find.text('Sesiones previstas: 4').hitTestable();
      await tester.scrollUntilVisible(
        preview,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(preview, findsOneWidget);
      final exercise = find
          .widgetWithText(TextFormField, 'Ejercicio')
          .hitTestable();
      await tester.scrollUntilVisible(
        exercise,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(exercise, 'Sentadilla');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      final save = find.text('Crear planificación').hitTestable();
      await tester.scrollUntilVisible(
        save,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repository.scheduled?['weekdays'], [trainingToday().weekday]);
      expect(repository.scheduled?['intervalWeeks'], 1);
      expect(repository.scheduled?['requestKey'], isNotEmpty);
    },
  );
}
