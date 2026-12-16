import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/progression_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/progress_screen.dart';

class _Repository extends ProgressionRepository {
  int inboxCalls = 0;
  bool inboxAvailable = false;
  bool progressAvailable = true;
  bool paused = false;

  @override
  Future<Map<String, dynamic>> overview() async {
    if (!progressAvailable) {
      throw StateError('Progreso temporalmente fuera de línea');
    }
    return {
      'today': '2026-12-16',
      'compliance': {
        'currentDays': 3,
        'bestDays': 4,
        'completedDaysThisWeek': 2,
        'plannedDaysThisWeek': 4,
      },
      'pauses': [
        if (paused) {'start': '2026-12-16', 'end': null},
      ],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> quests() async => [];
  @override
  Future<void> pause(String? end, String reason) async => paused = true;
  @override
  Future<void> resume() async => paused = false;
  @override
  Future<List<Map<String, dynamic>>> messages() async {
    inboxCalls++;
    if (!inboxAvailable) throw StateError('Servicio no disponible');
    return [
      {'id': 'm1', 'message': 'Rutina completada'},
    ];
  }
}

void main() {
  testWidgets('El resumen funciona incluso si Avisos está fuera de línea', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repository();
    await tester.pumpWidget(
      MaterialApp(home: ProgressScreen(repository: repo)),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 de 4 días cumplidos'), findsOneWidget);
    expect(repo.inboxCalls, 0);
    await tester.tap(find.text('Avisos'));
    await tester.pumpAndSettle();
    expect(find.text('Avisos temporalmente no disponibles.'), findsOneWidget);
    expect(find.text('Aún no tienes avisos.'), findsNothing);
    repo.inboxAvailable = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Rutina completada'), findsOneWidget);
    await tester.tap(find.text('Resumen'));
    await tester.pumpAndSettle();
    expect(find.text('2 de 4 días cumplidos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sin datos iniciales no muestra métricas en cero', (
    tester,
  ) async {
    final repo = _Repository()..progressAvailable = false;
    await tester.pumpWidget(
      MaterialApp(home: ProgressScreen(repository: repo)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar tu progreso.'), findsOneWidget);
    expect(find.text('Racha de días'), findsNothing);
    expect(find.text('Aún no hay días planificados'), findsNothing);
  });

  testWidgets('Pausar y reanudar sigue funcionando en Resumen', (tester) async {
    final repo = _Repository();
    await tester.pumpWidget(
      MaterialApp(home: ProgressScreen(repository: repo)),
    );
    await tester.pumpAndSettle();
    final pause = find.text('Pausar planificación');
    await tester.ensureVisible(pause);
    await tester.pumpAndSettle();
    await tester.tap(pause);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pausar'));
    await tester.pumpAndSettle();
    expect(repo.paused, isTrue);
    final resume = find.text('Reanudar planificación');
    await tester.ensureVisible(resume);
    await tester.pumpAndSettle();
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(repo.paused, isFalse);
    expect(repo.inboxCalls, 0);
  });
}
