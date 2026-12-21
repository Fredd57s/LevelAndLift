import 'dart:async';

import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/features/notifications/domain/notification.dart';
import 'package:level_and_lift_app/features/notifications/data/notifications_repository.dart';
import 'package:level_and_lift_app/features/notifications/presentation/notifications_provider.dart';
import 'package:level_and_lift_app/features/notifications/presentation/notifications_screen.dart';
import 'package:provider/provider.dart';

import 'fixtures/dashboard_fixture.dart';

import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/sports_dashboard_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/progression_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/progress_screen.dart';

class _Repository extends ProgressionRepository {
  int inboxCalls = 0;
  int planWrites = 0;
  Completer<void>? writeGate;
  Completer<void>? overviewGate;
  bool inboxAvailable = false;
  bool progressAvailable = true;
  bool paused = false;
  bool resumed = false;

  @override
  Future<Map<String, dynamic>> overview() async {
    final gate = overviewGate;
    if (gate != null) await gate.future;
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
        if (paused || resumed)
          {
            'start': '2026-12-16',
            'end': null,
            'resumedOn': resumed ? '2026-12-16' : null,
          },
      ],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> quests() async => [];
  @override
  Future<void> pause(String? end, String reason) async {
    planWrites++;
    final gate = writeGate;
    if (gate != null) await gate.future;
    paused = true;
    resumed = false;
  }

  @override
  Future<void> resume() async {
    planWrites++;
    final gate = writeGate;
    if (gate != null) await gate.future;
    paused = false;
    resumed = true;
  }

  @override
  Future<List<Map<String, dynamic>>> messages() async {
    inboxCalls++;
    if (!inboxAvailable) throw StateError('Servicio no disponible');
    return [
      {'id': 'm1', 'message': 'Rutina completada'},
    ];
  }
}

class _Notifications extends NotificationsRepository {
  _Notifications(this.repo);
  final _Repository repo;
  @override
  Future<List<AthleteNotification>> list() async => (await repo.messages())
      .map(
        (v) => AthleteNotification(
          id: v['id'] as String,
          message: v['message'] as String,
          read: false,
        ),
      )
      .toList();
  @override
  Future<int> unreadCount() async => repo.inboxAvailable ? 1 : 0;
}

Widget _app(_Repository repo) {
  final auth = DashboardAccount();
  final dashboard = SportsDashboardProvider(
    auth,
    progressionRepository: repo,
    gameRepository: DashboardGameFixture(),
    retryDelays: const [],
  );
  final notifications = NotificationsProvider(
    auth,
    repository: _Notifications(repo),
  );
  addTearDown(notifications.dispose);
  addTearDown(dashboard.dispose);
  addTearDown(auth.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<NotificationsProvider>.value(value: notifications),
    ],
    child: MaterialApp(
      home: ProgressScreen(dashboard: dashboard),
      routes: {AppRoutes.notifications: (_) => const NotificationsScreen()},
    ),
  );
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
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('2 de 4 días cumplidos'), 160);
    expect(find.text('2 de 4 días cumplidos'), findsOneWidget);
    expect(repo.inboxCalls, 0);
    await tester.ensureVisible(find.text('Avisos'));
    await tester.tap(find.text('Avisos'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar la bandeja.'), findsOneWidget);
    expect(find.text('Aún no tienes avisos.'), findsNothing);
    repo.inboxAvailable = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Rutina completada'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('2 de 4 días cumplidos'), 160);
    expect(find.text('2 de 4 días cumplidos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sin datos iniciales no muestra métricas en cero', (
    tester,
  ) async {
    final repo = _Repository()..progressAvailable = false;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No pudimos cargar tu progreso.'),
      160,
    );
    expect(find.text('No pudimos cargar tu progreso.'), findsOneWidget);
    expect(find.text('Racha de días'), findsNothing);
    expect(find.text('Aún no hay días planificados'), findsNothing);
  });

  testWidgets('Pausar y reanudar sigue funcionando en Resumen', (tester) async {
    final repo = _Repository();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    final pause = find.text('Pausar planificación');
    await tester.ensureVisible(pause);
    await tester.pumpAndSettle();
    await tester.tap(pause);
    await tester.pumpAndSettle();
    final confirm = find.text('Pausar');
    repo.writeGate = Completer<void>();
    await tester.tap(confirm);
    final updating = find.widgetWithText(OutlinedButton, 'Actualizando…');
    final resuming = find.text('Reanudar planificación');
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(updating).onPressed, isNull);
    await tester.tap(updating);
    expect(repo.planWrites, 1);
    repo.overviewGate = Completer<void>();
    repo.writeGate!.complete();
    await tester.pump();
    expect(tester.widget<OutlinedButton>(updating).onPressed, isNull);
    expect(resuming, findsNothing);
    repo.overviewGate!.complete();
    await tester.pumpAndSettle();
    expect(repo.paused, isTrue);
    final resume = resuming;
    await tester.ensureVisible(resume);
    await tester.pumpAndSettle();
    repo.writeGate = Completer<void>();
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(updating).onPressed, isNull);
    await tester.tap(updating);
    expect(repo.planWrites, 2);
    repo.overviewGate = Completer<void>();
    repo.writeGate!.complete();
    await tester.pump();
    expect(tester.widget<OutlinedButton>(updating).onPressed, isNull);
    expect(pause, findsNothing);
    repo.overviewGate!.complete();
    await tester.pumpAndSettle();
    expect(repo.paused, isFalse);
    expect(resume, findsNothing);
    expect(pause, findsOneWidget);
    expect(find.text('Tu planificación está pausada.'), findsNothing);
    final history = find.text('Historial de pausas');
    await tester.ensureVisible(history);
    await tester.pumpAndSettle();
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.textContaining('Reanudada el'), findsOneWidget);
    expect(repo.inboxCalls, 0);
  });
}
