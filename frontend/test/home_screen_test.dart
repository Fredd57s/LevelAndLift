import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/data/home_dashboard_repository.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/rpg_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/home_screen.dart';

class FixtureDashboard extends HomeDashboardRepository {
  FixtureDashboard({this.fail = false});
  final bool fail;

  @override
  Future<HomeDashboardData> load(DateTime start) async {
    if (fail) throw StateError('offline');
    return const HomeDashboardData(
      days: [
        WeeklyDay(planned: 1, completed: 1),
        WeeklyDay(planned: 1),
        WeeklyDay(paused: 1),
        WeeklyDay(),
        WeeklyDay(),
        WeeklyDay(),
        WeeklyDay(),
      ],
    );
  }
}

Widget _app(HomeDashboardRepository repository) {
  final auth = AuthProvider()
    ..currentUser = UserEntity(id: 'fixture', username: 'Freddy');
  final rpg = RpgProvider()
    ..player = const PlayerStats(
      id: 'fixture',
      level: 1,
      xp: 100,
      hp: 90,
      streakDays: 6,
    );

  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => auth),
      ChangeNotifierProvider(create: (_) => rpg),
    ],
    child: MaterialApp(
      home: HomeScreen(
        dashboardRepository: repository,
        now: () => DateTime(2026, 11, 2),
      ),
      routes: {
        AppRoutes.quests: (_) =>
            const Scaffold(body: Text('quest-destination')),
        AppRoutes.progress: (_) =>
            const Scaffold(body: Text('progress-destination')),
        AppRoutes.athlete: (_) =>
            const Scaffold(body: Text('athlete-destination')),
      },
    ),
  );
}

void main() {
  testWidgets(
    'El resumen presenta las sesiones y cabe en una pantalla estrecha',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app(FixtureDashboard()));
      await tester.pumpAndSettle();
      expect(find.text('Avance semanal'), findsOneWidget);
      expect(find.text('1 de 2 sesiones completadas'), findsOneWidget);
      expect(
        find.byTooltip('2 nov, hoy · Completado · 1 de 1'),
        findsOneWidget,
      );
      expect(find.byTooltip('4 nov · Pausa programada'), findsOneWidget);
      expect(find.text('Racha · 6 días'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('100 / 1000 XP'), 180);
      expect(find.text('90 / 100 HP'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Ver sugerencias'), 180);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Los accesos de Inicio abren las rutas correspondientes', (
    tester,
  ) async {
    for (final (label, destination) in [
      ('Ver misiones', 'quest-destination'),
      ('Freddy', 'athlete-destination'),
      ('Ver sugerencias', 'progress-destination'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(FixtureDashboard()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(destination), findsOneWidget);
    }
  });

  testWidgets(
    'Un fallo inicial conserva las estadísticas sin inventar avance semanal',
    (tester) async {
      await tester.pumpWidget(_app(FixtureDashboard(fail: true)));
      await tester.pumpAndSettle();
      expect(find.text('100 / 1000 XP'), findsOneWidget);
      expect(find.text('Sin datos de la semana'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Sin sesiones activas esta semana'), findsNothing);
    },
  );
}
