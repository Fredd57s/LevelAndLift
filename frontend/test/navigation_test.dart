import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/features/achievements/data/achievements_repository.dart';
import 'package:level_and_lift_app/features/achievements/domain/achievement.dart';
import 'package:level_and_lift_app/core/widgets/custom_nav_bar.dart';
import 'package:level_and_lift_app/core/widgets/lift_theme.dart';
import 'package:level_and_lift_app/main.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/app/app_router.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/auth/presentation/screens/login_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/rpg_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/home_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/athlete_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/progress_screen.dart';
import 'package:level_and_lift_app/features/quests/presentation/quests_screen.dart';
import 'package:level_and_lift_app/features/quests/presentation/create_quest_screen.dart';
import 'package:level_and_lift_app/features/quests/data/training_repository.dart';

class NavigationAchievementsRepository extends AchievementsRepository {
  @override
  Future<AchievementSummary> read() async => const AchievementSummary(
    unlocked: 0,
    total: 4,
    percentage: 0,
    timeZone: 'America/Guayaquil',
    achievements: [],
  );
}

class NavigationTrainingRepository extends TrainingRepository {
  int reads = 0;
  @override
  Future<List<Map<String, dynamic>>> list() async {
    reads++;
    return [];
  }
}

Widget tab(int index) => Scaffold(
  body: Text('section-$index'),
  bottomNavigationBar: CustomNavBar(currentIndex: index),
);

class LocalAuth extends AuthProvider {
  LocalAuth() {
    currentUser = UserEntity(id: 'u', username: 'Atleta de prueba');
  }
  @override
  Future<void> logout() async {
    currentUser = null;
    notifyListeners();
  }
}

void main() {
  testWidgets('La navegación usa el fondo oscuro de la aplicación', (
    tester,
  ) async {
    final auth = LocalAuth();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: const LevelAndLiftApp(),
      ),
    );
    await tester.pumpAndSettle();
    final navigator = find.byType(Navigator);
    final theme = Theme.of(tester.element(navigator));
    expect(theme.scaffoldBackgroundColor, LiftTheme.background);
    final transition =
        theme.pageTransitionsTheme.builders[TargetPlatform.android]
            as PredictiveBackPageTransitionsBuilder;
    expect(transition.fallbackColor, LiftTheme.background);
    final backdrop = find.ancestor(
      of: navigator,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == LiftTheme.background,
      ),
    );
    expect(backdrop, findsOneWidget);
  });

  testWidgets(
    'Crear planificación abre el formulario con el router real y acepta el resultado bool',
    (tester) async {
      final auth = LocalAuth();
      final repository = NavigationTrainingRepository();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: Builder(
            builder: (context) => MaterialApp(
              navigatorKey: navigator,
              home: QuestsScreen(repository: repository),
              onGenerateRoute: (settings) =>
                  AppRouter.generate(context, settings),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.reads, 1);
      await tester.tap(find.text('Crear planificación'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Nueva planificación'), findsOneWidget);
      expect(find.text('Programación'), findsOneWidget);
      expect(find.text('Un día'), findsOneWidget);
      // A successful save returns true and must refresh the original list.
      navigator.currentState!.pop<bool>(true);
      await tester.pumpAndSettle();
      expect(repository.reads, 2);
      expect(find.text('Misiones'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('La ruta de creación conserva bool también con sesión expirada', (
    tester,
  ) async {
    final auth = LocalAuth()..currentUser = null;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              final route = AppRouter.generate(
                context,
                const RouteSettings(name: AppRoutes.createQuest),
              );
              expect(route, isA<MaterialPageRoute<bool>>());
              expect(
                (route as MaterialPageRoute<bool>).builder(context),
                isA<LoginScreen>(),
              );
              return const SizedBox();
            },
          ),
        ),
      ),
    );
  });
  testWidgets('Las cuatro secciones navegan sin acumular rutas', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: tab(0),
        routes: {for (var i = 0; i < 4; i++) AppRoutes.tabs[i]: (_) => tab(i)},
      ),
    );
    for (final index in [1, 2, 3, 0]) {
      await tester.tap(find.byType(HoverNavItem).at(index));
      await tester.pumpAndSettle();
      expect(find.text('section-$index'), findsOneWidget);
      expect(
        tester.widget<CustomNavBar>(find.byType(CustomNavBar)).currentIndex,
        index,
      );
      expect(navigator.currentState!.canPop(), isFalse);
    }
    final current = ModalRoute.of(tester.element(find.text('section-0')));
    await tester.tap(find.byType(HoverNavItem).at(0));
    await tester.pumpAndSettle();
    expect(
      ModalRoute.of(tester.element(find.text('section-0'))),
      same(current),
    );
  });
  testWidgets('El router protege la sesión y asigna las pantallas reales', (
    tester,
  ) async {
    final auth = LocalAuth();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              for (final entry in <String, Type>{
                AppRoutes.home: HomeScreen,
                AppRoutes.quests: QuestsScreen,
                AppRoutes.progress: ProgressScreen,
                AppRoutes.athlete: AthleteScreen,
                AppRoutes.createQuest: CreateQuestScreen,
              }.entries) {
                final route = AppRouter.generate(
                  context,
                  RouteSettings(name: entry.key),
                ) as MaterialPageRoute;
                expect(route.builder(context).runtimeType, entry.value);
              }
              final history = AppRouter.generate(
                context,
                const RouteSettings(name: AppRoutes.history),
              ) as MaterialPageRoute;
              expect(
                (history.builder(context) as QuestsScreen).history,
                isTrue,
              );
              auth.currentUser = null;
              final protected = AppRouter.generate(
                context,
                const RouteSettings(name: AppRoutes.quests),
              ) as MaterialPageRoute;
              expect(protected.builder(context), isA<LoginScreen>());
              return const SizedBox();
            },
          ),
        ),
      ),
    );
  });
  testWidgets(
    'Una misión sin guardar permite cancelar o confirmar el cambio de sección',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: tab(1),
          routes: {
            AppRoutes.createQuest: (_) => const CreateQuestScreen(),
            AppRoutes.home: (_) => tab(0),
            AppRoutes.quests: (_) => tab(1),
          },
        ),
      );
      navigator.currentState!.pushNamed(AppRoutes.createQuest);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Rutina pendiente',
      );
      await tester.pump();
      await tester.tap(find.byType(HoverNavItem).at(0));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Rutina pendiente'), findsOneWidget);
      await tester.tap(find.byType(HoverNavItem).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('section-1'), findsOneWidget);
      expect(navigator.currentState!.canPop(), isFalse);
    },
  );
  testWidgets('Volver desde una misión solicita confirmar los cambios', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: tab(1),
        routes: {AppRoutes.createQuest: (_) => const CreateQuestScreen()},
      ),
    );
    navigator.currentState!.pushNamed(AppRoutes.createQuest);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Pendiente');
    await tester.pump();
    await navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('section-1'), findsOneWidget);
  });
  testWidgets('Cerrar sesión desde Atleta borra el perfil y vuelve al login', (
    tester,
  ) async {
    final auth = LocalAuth();
    final rpg = RpgProvider();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<RpgProvider>.value(value: rpg),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          home: AthleteScreen(
            achievementsRepository: NavigationAchievementsRepository(),
          ),
          routes: {
            AppRoutes.login: (_) =>
                const Scaffold(body: Text('session-closed')),
          },
        ),
      ),
    );
    expect(find.text('Atleta de prueba'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 200);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(auth.currentUser, isNull);
    expect(rpg.player.id, isEmpty);
    expect(find.text('session-closed'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isFalse);
  });
}
