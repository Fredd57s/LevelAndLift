import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';
import 'package:level_and_lift_app/features/quests/presentation/quests_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/dashboard_game_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/home_dashboard_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/rpg_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/sports_dashboard_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/home_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/progress_screen.dart';

import 'fixtures/dashboard_fixture.dart';

class ClosingTraining extends TrainingRepository {
  ClosingTraining(this.game);
  final DashboardGameFixture game;
  int completions = 0;
  @override
  Future<List<Map<String, dynamic>>> list() async => [
    {
      'questId': 'closing',
      'title': 'Sesión comprobable',
      'status': 'IN_PROGRESS',
      'scheduledDate': '2020-01-01',
      'exercises': <Map<String, dynamic>>[
        {
          'id': 'press',
          'name': 'Press',
          'targetSets': 2,
          'targetReps': 8,
          'targetWeightKg': 10,
          'completedSets': 2,
          'completedReps': 8,
          'completedWeightKg': 10,
        },
      ],
    },
  ];
  @override
  Future<void> complete(String id) async {
    completions++;
    game.pending = 1;
  }
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DashboardAccount auth;
  late DashboardProgressFixture progress;
  late DashboardGameFixture game;
  late SportsDashboardProvider dashboard;
  setUp(() {
    auth = DashboardAccount();
    progress = DashboardProgressFixture();
    game = DashboardGameFixture();
    dashboard = SportsDashboardProvider(
      auth,
      progressionRepository: progress,
      gameRepository: game,
      retryDelays: const [],
    );
  });
  tearDown(() {
    dashboard.dispose();
    auth.dispose();
  });

  Widget app(Widget home) => MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<SportsDashboardProvider>.value(value: dashboard),
      ChangeNotifierProvider(create: (_) => RpgProvider()),
    ],
    child: MaterialApp(
      home: home,
      routes: {
        AppRoutes.home: (_) => HomeScreen(now: () => DateTime(2026, 11, 2)),
        AppRoutes.progress: (_) => const ProgressScreen(),
        AppRoutes.advancedStatistics: (_) =>
            const Scaffold(body: Text('filtered-statistics')),
      },
    ),
  );

  test(
    'loads independently and does not invent zero on a failed service',
    () async {
      final delayedProgress = Completer<Map<String, dynamic>>();
      final delayedGame = Completer<PlayerStats>();
      progress.overviewResponse = delayedProgress.future;
      progress.failQuests = true;
      game.playerResponse = delayedGame.future;
      game.pending = 1;
      final loading = dashboard.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(dashboard.progress.overview.loading, isTrue);
      expect(dashboard.progress.routineList.problem, isNotNull);
      expect(dashboard.rewards.value, 1);
      delayedGame.complete(
        const PlayerStats(id: 'fixture', level: 2, xp: 80, hp: 65),
      );
      await Future<void>.delayed(Duration.zero);
      expect(dashboard.player.value!.hp, 65);
      expect(dashboard.progress.overview.loading, isTrue);
      delayedProgress.complete({
        'compliance': {'currentDays': 4},
      });
      await loading;
      expect(
        dashboard.progress.overview.value!['compliance']['currentDays'],
        4,
      );
      expect(dashboard.progress.routineList.value, isNull);
    },
  );

  test(
    'failed refresh keeps labelled last valid data; retry recovers one section',
    () async {
      await dashboard.refresh();
      game.failPlayer = true;
      game.failRewards = true;
      progress.failOverview = true;
      await dashboard.refresh();
      expect(dashboard.player.value!.xp, 100);
      expect(dashboard.player.problem, isNotNull);
      expect(dashboard.rewards.value, 0);
      expect(dashboard.rewards.problem, isNotNull);
      expect(dashboard.progress.quests, hasLength(3));
      game.failPlayer = false;
      game.xp = 200;
      await dashboard.loadPlayer();
      expect(dashboard.player.value!.xp, 200);
      expect(dashboard.player.problem, isNull);
      expect(dashboard.progress.overview.problem, isNotNull);
    },
  );

  test('switching accounts discards late game and progress responses and logout clears all', () async {
    final oldPlayer = Completer<PlayerStats>();
    final oldProgress = Completer<Map<String, dynamic>>();
    game.playerResponse = oldPlayer.future;
    progress.overviewResponse = oldProgress.future;
    final oldLoad = dashboard.refresh();
    game.playerResponse = null;
    progress.overviewResponse = null;
    game.xp = 7;
    auth.switchTo('second');
    expect(dashboard.player.value, isNull);
    expect(dashboard.progress.overview.value, isNull);
    await dashboard.refresh();
    oldPlayer.complete(
      const PlayerStats(id: 'fixture', level: 5, xp: 999, hp: 1),
    );
    oldProgress.complete({
      'compliance': {'currentDays': 999},
    });
    await oldLoad;
    expect(dashboard.player.value!.id, 'second');
    expect(dashboard.player.value!.xp, 7);
    expect(dashboard.progress.data['compliance']['currentDays'], 6);
    auth.switchTo(null);
    expect(dashboard.player.value, isNull);
    expect(dashboard.rewards.value, isNull);
    expect(dashboard.progress.data, isEmpty);
  });

  testWidgets(
    'bounded refresh observes delayed rewards and XP after a completion',
    (tester) async {
      dashboard.dispose();
      dashboard = SportsDashboardProvider(
        auth,
        progressionRepository: progress,
        gameRepository: game,
        retryDelays: const [Duration(seconds: 1), Duration(seconds: 1)],
      );
      game.pending = 1;
      await dashboard.refresh(afterMutation: true);
      expect(dashboard.rewards.value, 1);
      game.pending = 0;
      game.xp = 350;
      game.hp = 100;
      await tester.pump(const Duration(seconds: 1));
      expect(dashboard.rewards.value, 0);
      expect(dashboard.player.value!.xp, 350);
      await tester.pump(const Duration(seconds: 1));
      final reads = game.reads;
      await tester.pump(const Duration(seconds: 10));
      expect(game.reads, reads);
    },
  );

  testWidgets('foreground return reloads and logout cancels pending checks', (
    tester,
  ) async {
    dashboard.dispose();
    dashboard = SportsDashboardProvider(
      auth,
      progressionRepository: progress,
      gameRepository: game,
      retryDelays: const [Duration(seconds: 1)],
    );
    game.pending = 1;
    await dashboard.refresh();
    dashboard.didChangeAppLifecycleState(AppLifecycleState.paused);
    final reads = game.reads;
    await tester.pump(const Duration(seconds: 2));
    expect(game.reads, reads);
    game.xp = 400;
    dashboard.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(dashboard.player.value!.xp, 400);
    auth.switchTo(null);
    final afterLogout = game.reads;
    await tester.pump(const Duration(seconds: 3));
    expect(game.reads, afterLogout);
    expect(dashboard.player.value, isNull);
  });

  test('calendar uses the business zone and neutral sessions do not become objectives', () {
    final data = HomeDashboardData.fromQuests([
      {'status': 'COMPLETED', 'completedAt': '2026-11-03T04:59:59Z'},
      {'status': 'COMPLETED', 'completedAt': '2026-11-03T05:00:00Z'},
      {'status': 'PAUSED', 'scheduledDate': '2026-11-04'},
      {'status': 'CANCELLED', 'scheduledDate': '2026-11-05'},
    ], DateTime(2026, 11, 2));
    expect(data.days[0].completed, 1);
    expect(data.days[1].completed, 1);
    expect(data.planned, 2);
    expect(data.days[2].paused, 1);
    expect(data.days[3].cancelled, 1);
  });

  test('game transport uses Gateway paths without an owner parameter and rejects missing status', () async {
    final paths = <String>[];
    final repository = DashboardGameRepository(
      api: TrainingApi(
        client: MockClient((request) async {
          paths.add(request.url.path);
          expect(request.url.queryParameters, isEmpty);
          return http.Response(
            jsonEncode(
              request.url.path.endsWith('/stats')
                  ? {'level': 1, 'xp': 200, 'hp': 80}
                  : {'pendingCount': 2},
            ),
            200,
          );
        }),
      ),
    );
    expect((await repository.player('fixture')).hp, 80);
    expect(await repository.pendingRewards(), 2);
    expect(paths, ['/api/player/stats', '/api/player/rewards']);
    final invalid = DashboardGameRepository(
      api: TrainingApi(
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
    );
    await expectLater(
      invalid.pendingRewards(),
      throwsA(isA<TrainingApiException>()),
    );
  });

  testWidgets(
    'home shows independent errors and empty training without hiding XP or progress',
    (tester) async {
      progress.failQuests = true;
      game.failRewards = true;
      await tester.pumpWidget(
        app(HomeScreen(now: () => DateTime(2026, 11, 2))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin datos de la semana'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Racha · 6 días'), 160);
      expect(find.text('Racha · 6 días'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('100 / 1000 XP'), 160);
      expect(find.text('90 / 100 HP'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No se pudo consultar el estado de recompensas.'),
        160,
      );
      expect(find.text('Sin recompensas pendientes'), findsNothing);
      progress.failQuests = false;
      progress.empty = true;
      await dashboard.progress.loadQuests();
      await tester.scrollUntilVisible(
        find.text('Sin sesiones activas esta semana'),
        -200,
      );
      expect(find.text('Sin sesiones activas esta semana'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'pause and resume refresh the shared home panel and training calendar',
    (tester) async {
      await tester.pumpWidget(
        app(HomeScreen(now: () => DateTime(2026, 11, 2))),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Gestionar planificación'),
        150,
      );
      await tapVisible(tester, find.text('Gestionar planificación'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Pausar planificación'), 160);
      await tapVisible(tester, find.text('Pausar planificación'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Pausar'));
      await tester.pumpAndSettle();
      expect(progress.pauseCalls, 1);
      expect(dashboard.progress.data['pauses'], hasLength(1));
      expect(dashboard.progress.quests[1]['status'], 'PAUSED');
      await tester.scrollUntilVisible(find.text('Reanudar planificación'), 160);
      await tapVisible(tester, find.text('Reanudar planificación'));
      await tester.pumpAndSettle();
      expect(progress.resumeCalls, 1);
      expect(dashboard.progress.data['pauses'], isEmpty);
      expect(dashboard.progress.quests[1]['status'], 'PENDING');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'completing a mission refreshes dashboard, shows pending and later confirms XP',
    (tester) async {
      final training = ClosingTraining(game);
      await tester.pumpWidget(app(QuestsScreen(repository: training)));
      await tester.pumpAndSettle();
      expect(find.byType(QuestsScreen), findsOneWidget);
      expect(find.byType(ListView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.text('Sesión comprobable'));
      await tester.pumpAndSettle();
      final complete = find.widgetWithText(FilledButton, 'Completar misión');
      await tester.scrollUntilVisible(complete, 150);
      await tapVisible(tester, complete);
      await tester.pumpAndSettle();
      expect(training.completions, 1);
      expect(dashboard.rewards.value, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        app(HomeScreen(now: () => DateTime(2026, 11, 2))),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Recompensas en proceso: 1'),
        160,
      );
      expect(find.text('Recompensas en proceso: 1'), findsOneWidget);
      game.pending = 0;
      game.xp = 200;
      await tapVisible(tester, find.text('Comprobar recompensas'));
      await tester.pumpAndSettle();
      expect(find.text('Sin recompensas pendientes'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('200 / 1000 XP'), -150);
      expect(find.text('200 / 1000 XP'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('home opens existing filtered comparison and history', (
    tester,
  ) async {
    await tester.pumpWidget(app(HomeScreen(now: () => DateTime(2026, 11, 2))));
    await tester.pumpAndSettle();
    final link = find.text('Comparativa e historial por ejercicio');
    await tester.scrollUntilVisible(link, 150);
    await tapVisible(tester, link);
    await tester.pumpAndSettle();
    expect(find.text('filtered-statistics'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
