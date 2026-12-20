import 'fixtures/dashboard_fixture.dart';

import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/sports_dashboard_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/home_screen.dart';

class FixtureDashboard extends DashboardProgressFixture {
  FixtureDashboard({bool fail = false}) {
    failQuests = fail;
  }
}

Widget _app(FixtureDashboard repository) {
  final auth = DashboardAccount();
  final dashboard = SportsDashboardProvider(
    auth,
    progressionRepository: repository,
    gameRepository: DashboardGameFixture(),
    retryDelays: const [],
  );
  addTearDown(dashboard.dispose);
  addTearDown(auth.dispose);

  return MultiProvider(
    providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
    child: MaterialApp(
      home: HomeScreen(dashboard: dashboard, now: () => DateTime(2026, 11, 2)),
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
      await tester.scrollUntilVisible(find.text('Racha · 6 días'), 160);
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
