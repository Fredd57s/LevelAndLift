import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
  final bool fail;
  FixtureDashboard({this.fail = false});
  @override
  Future<HomeDashboardData> load(DateTime start) async {
    if (fail) throw Exception('offline');
    return const HomeDashboardData(
      workoutsByDay: [2, 5, 1, 2, 5, 4, 3],
      stagnatedExercises: ['sentadilla'],
    );
  }
}

Future<void> fonts() async {
  final font = FontLoader('HomeDisplay')
    ..addFont(rootBundle.load('assets/fonts/postnobillscolombo-regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/postnobillscolombo-bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/postnobillscolombo-extrabold.ttf'));
  await font.load();
  const fontRoot = String.fromEnvironment('PREVIEW_FONT_ROOT');
  if (fontRoot.isNotEmpty) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File('$fontRoot/materialicons-regular.otf')
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)),
      );
    await icons.load();
    final roboto = FontLoader('Roboto');
    for (final file in ['roboto-regular.ttf', 'roboto-bold.ttf']) {
      roboto.addFont(
        File('$fontRoot/$file')
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)),
      );
    }
    await roboto.load();
  }
}

Widget app({
  required HomeDashboardRepository repository,
  GlobalKey? captureKey,
  GlobalKey<NavigatorState>? navigator,
}) {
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
      navigatorKey: navigator,
      theme: ThemeData(primarySwatch: Colors.deepPurple, fontFamily: 'Roboto'),
      home: RepaintBoundary(
        key: captureKey,
        child: HomeScreen(
          dashboardRepository: repository,
          now: () => DateTime(2026, 11, 2),
        ),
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
  testWidgets('El Home reproduce la composición y admite pantallas pequeñas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(399, 879);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(fonts);
    final capture = GlobalKey();
    await tester.pumpWidget(
      app(repository: FixtureDashboard(), captureKey: capture),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/logo.png'),
        tester.element(find.byType(HomeScreen)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Avance Semanal'), findsOneWidget);
    expect(find.text('Gimnasta Nivel 1'), findsOneWidget);
    expect(find.text('XP (100/1000)'), findsOneWidget);
    expect(find.text('Racha: 6 días'), findsOneWidget);
    expect(find.text('Sugerencias de IA'), findsOneWidget);
    expect(find.text('Más Créditos'), findsOneWidget);
    expect(find.text('Upgrade To Premium'), findsOneWidget);
    expect(tester.takeException(), isNull);
    const output = String.fromEnvironment('HOME_PREVIEW_PATH');
    if (output.isNotEmpty) {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(output).parent.create(recursive: true);
        await File(output).writeAsBytes(bytes!.buffer.asUint8List());
      });
    }
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Upgrade To Premium'), 200);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Añadir Avance abre misiones y el avatar abre Atleta', (
    tester,
  ) async {
    await tester.pumpWidget(app(repository: FixtureDashboard()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Añadir Avance'));
    await tester.tap(find.text('Añadir Avance'));
    await tester.pumpAndSettle();
    expect(find.text('quest-destination'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(repository: FixtureDashboard()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bienvenido,\nFreddy'));
    await tester.pumpAndSettle();
    expect(find.text('athlete-destination'), findsOneWidget);
  });
  testWidgets('Créditos informa su disponibilidad y abre Progreso', (
    tester,
  ) async {
    await tester.pumpWidget(app(repository: FixtureDashboard()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Más Créditos'));
    await tester.tap(find.text('Más Créditos'));
    await tester.pumpAndSettle();
    expect(find.text('Créditos de IA'), findsOneWidget);
    expect(find.textContaining('próximamente'), findsOneWidget);
    await tester.tap(find.text('Ver mis sugerencias'));
    await tester.pumpAndSettle();
    expect(find.text('progress-destination'), findsOneWidget);
  });
  testWidgets(
    'Sin conexión conserva las estadísticas y presenta un reintento',
    (tester) async {
      await tester.pumpWidget(app(repository: FixtureDashboard(fail: true)));
      await tester.pumpAndSettle();
      expect(find.text('XP (100/1000)'), findsOneWidget);
      expect(find.textContaining('Desliza para reintentar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
