import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/app/app_router.dart';
import 'package:level_and_lift_app/features/auth/domain/user_entity.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/achievements/domain/achievement.dart';
import 'package:level_and_lift_app/features/achievements/data/achievements_repository.dart';
import 'package:level_and_lift_app/features/achievements/presentation/achievements_provider.dart';
import 'package:level_and_lift_app/features/achievements/presentation/achievements_screen.dart';

class Account extends AuthProvider {
  Account() {
    switchTo('a');
  }
  void switchTo(String? id) {
    currentUser = id == null ? null : UserEntity(id: id, username: id);
    notifyListeners();
  }
}

Map<String, dynamic> response() => {
  'unlocked': 1,
  'total': 4,
  'percentage': 25,
  'timeZone': 'America/Guayaquil',
  'achievements': [
    for (var i = 0; i < 4; i++)
      {
        'id': 'badge-$i',
        'code': const [
          'FIRST_MISSION',
          'FIRST_RECORD',
          'CONSISTENCY_7',
          'COMEBACK',
        ][i],
        'title': const [
          'Primera misión',
          'Primer récord',
          'Constancia',
          'De vuelta',
        ][i],
        'description': 'Descripción $i',
        'condition': 'Condición verificable $i',
        'unlocked': i == 0,
        'unlockedOn': i == 0 ? '2026-12-20' : null,
        'current': i == 0 ? 1 : 0,
        'target': i == 2 ? 7 : 1,
      },
  ],
};

class FakeAchievements extends AchievementsRepository {
  Completer<AchievementSummary>? pending;
  bool fails = false;
  int reads = 0;
  @override
  Future<AchievementSummary> read() async {
    reads++;
    if (fails) {
      throw const TrainingApiException('Servicio temporalmente indisponible');
    }
    return pending == null
        ? AchievementSummary.fromJson(response())
        : await pending!.future;
  }
}

void main() {
  test(
    'owned transport uses GET with no account identifier or mutation',
    () async {
      final repository = AchievementsRepository(
        api: TrainingApi(
          client: MockClient((request) async {
            expect(request.method, 'GET');
            expect(request.url.path, '/api/player/achievements');
            expect(request.url.query, isEmpty);
            expect(request.body, isEmpty);
            return http.Response(jsonEncode(response()), 200);
          }),
        ),
      );
      final summary = await repository.read();
      expect(summary.unlocked, 1);
      expect(summary.achievements.first.dateLabel, '20/12/2026');
    },
  );
  test('switching accounts clears awards and ignores late requests', () async {
    final auth = Account();
    final repo = FakeAchievements();
    final provider = AchievementsProvider(auth, repository: repo);
    await provider.load();
    expect(provider.summary!.unlocked, 1);
    repo.pending = Completer<AchievementSummary>();
    final pending = provider.load();
    auth.switchTo('b');
    expect(provider.summary, isNull);
    repo.pending!.complete(AchievementSummary.fromJson(response()));
    expect(await pending, isFalse);
    expect(provider.summary, isNull);
    auth.switchTo(null);
    expect(await provider.load(), isFalse);
    provider.dispose();
    auth.dispose();
  });
  testWidgets(
    'all badge conditions and dates are visible without phone overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = Account();
      final repo = FakeAchievements();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(home: AchievementsScreen(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 de 4 insignias · 25%'), findsOneWidget);
      expect(find.text('Desbloqueado el 20/12/2026'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        final target = find.text('Condición: Condición verificable $i');
        await tester.scrollUntilVisible(target, 150);
        expect(target, findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );
  testWidgets('failed reads do not invent unlocked badges and retry recovers', (
    tester,
  ) async {
    final auth = Account();
    final repo = FakeAchievements()..fails = true;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(home: AchievementsScreen(repository: repo)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Servicio temporalmente indisponible'), findsOneWidget);
    expect(find.text('Primera misión'), findsNothing);
    repo.fails = false;
    await tester.tap(find.text('Actualizar logros'));
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.text('Primera misión'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
  testWidgets('profile overview exposes statistics and navigation', (
    tester,
  ) async {
    final auth = Account();
    final repo = FakeAchievements();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: Scaffold(body: AchievementOverview(repository: repo)),
          routes: {
            AppRoutes.achievements: (_) =>
                const Scaffold(body: Text('badges-opened')),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 4'), findsOneWidget);
    expect(find.text('25% de insignias desbloqueadas'), findsOneWidget);
    await tester.tap(find.text('Ver logros'));
    await tester.pumpAndSettle();
    expect(find.text('badges-opened'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
  testWidgets('real achievements route requires authentication', (
    tester,
  ) async {
    final auth = Account();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: Builder(
          builder: (context) => MaterialApp(
            navigatorKey: navigator,
            home: const Scaffold(),
            onGenerateRoute: (settings) =>
                AppRouter.generate(context, settings),
          ),
        ),
      ),
    );
    navigator.currentState!.pushNamed(AppRoutes.achievements);
    await tester.pumpAndSettle();
    expect(find.byType(AchievementsScreen), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    auth.switchTo(null);
    navigator.currentState!.pushNamed(AppRoutes.achievements);
    await tester.pumpAndSettle();
    expect(find.byType(AchievementsScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
  });
}
