import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:level_and_lift_app/app/app_router.dart';
import 'package:level_and_lift_app/core/navigation/app_routes.dart';
import 'package:level_and_lift_app/core/network/training_api.dart';
import 'package:level_and_lift_app/features/auth/presentation/providers/auth_provider.dart';
import 'package:level_and_lift_app/features/athlete_profile/presentation/sports_profile_provider.dart';
import 'package:level_and_lift_app/features/athlete_profile/presentation/sports_profile_screen.dart';
import 'package:level_and_lift_app/features/athlete_profile/domain/sports_profile.dart';
import 'package:level_and_lift_app/features/achievements/presentation/achievements_screen.dart';
import 'package:level_and_lift_app/features/notifications/domain/notification.dart';
import 'package:level_and_lift_app/features/notifications/data/notifications_repository.dart';
import 'package:level_and_lift_app/features/notifications/presentation/notifications_provider.dart';
import 'package:level_and_lift_app/features/notifications/presentation/notifications_screen.dart';
import 'package:level_and_lift_app/features/notifications/presentation/notification_preferences_screen.dart';
import 'package:level_and_lift_app/features/rpg_engine/domain/player_stats.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/providers/sports_dashboard_provider.dart';
import 'package:level_and_lift_app/features/rpg_engine/presentation/screens/athlete_screen.dart';

import 'fixtures/dashboard_fixture.dart';
import 'fixtures/profile22_fixture.dart';

Future<void> reach22(
  WidgetTester tester,
  Finder target, {
  double delta = 160,
}) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DashboardAccount auth;
  late RecoveryGame22 game;
  late SportsDashboardProvider dashboard;
  late MemoryNotifications22 repository;
  late NotificationsProvider notifications;
  late SportsProfileProvider profiles;
  late Profiles22 profileRepo;
  setUp(() {
    auth = DashboardAccount();
    game = RecoveryGame22();
    repository = MemoryNotifications22(auth);
    repository.records['fixture'] = [message22('one')];
    dashboard = SportsDashboardProvider(
      auth,
      progressionRepository: DashboardProgressFixture(),
      gameRepository: game,
      retryDelays: const [],
    );
    notifications = NotificationsProvider(auth, repository: repository);
    profileRepo = Profiles22(auth);
    profiles = SportsProfileProvider(auth, repository: profileRepo);
  });
  tearDown(() {
    profiles.dispose();
    notifications.dispose();
    dashboard.dispose();
    auth.dispose();
  });
  Widget app(Widget home) => MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<SportsDashboardProvider>.value(value: dashboard),
      ChangeNotifierProvider<NotificationsProvider>.value(value: notifications),
      ChangeNotifierProvider<SportsProfileProvider>.value(value: profiles),
    ],
    child: MaterialApp(
      home: home,
      routes: {
        AppRoutes.notifications: (_) => const NotificationsScreen(),
        AppRoutes.notificationPreferences: (_) =>
            const NotificationPreferencesScreen(),
        AppRoutes.sportsProfile: (_) => const SportsProfileScreen(),
        AppRoutes.achievements: (_) =>
            AchievementsScreen(repository: Achievements22()),
        AppRoutes.history: (_) =>
            const Scaffold(body: Text('training-history')),
        AppRoutes.login: (_) => const Scaffold(body: Text('login-destination')),
      },
    ),
  );
  Widget athlete() => AthleteScreen(
    achievementsRepository: Achievements22(),
    now: () => today22,
  );

  test(
    'recovery day uses Guayaquil, enforces cap and refuses unknown daily state',
    () {
      const player = PlayerStats(
        id: 'fixture',
        level: 1,
        xp: 0,
        hp: 25,
        lastRecoveryDate: '2026-12-19',
      );
      expect(player.canRecover(DateTime.utc(2026, 12, 20, 4, 59, 59)), isFalse);
      expect(player.canRecover(DateTime.utc(2026, 12, 20, 5)), isTrue);
      expect(
        const PlayerStats(
          id: 'fixture',
          level: 1,
          xp: 0,
          hp: 100,
        ).canRecover(today22),
        isFalse,
      );
      final unknown = PlayerStats.fromJson('fixture', {
        'level': 1,
        'xp': 0,
        'hp': 25,
      });
      expect(unknown.recoveryStateKnown, isFalse);
      expect(unknown.canRecover(today22), isFalse);
      expect(
        PlayerStats.fromJson('fixture', {
          'level': 1,
          'xp': 0,
          'hp': 25,
          'lastRecoveryDate': null,
        }).canRecover(today22),
        isTrue,
      );
    },
  );
  test('recovery uses confirmed HP, survives reload and blocks a second daily POST', () async {
    await dashboard.refresh();
    expect(await dashboard.recover(now: today22), isTrue);
    expect(dashboard.player.value!.hp, 100);
    expect(dashboard.player.value!.lastRecoveryDate, '2026-12-20');
    expect(await dashboard.recover(now: today22), isFalse);
    expect(game.posts, 1);
    await dashboard.loadPlayer();
    expect(dashboard.player.value!.recoveredToday(today22), isTrue);
  });
  test(
    'late stats cannot undo successful recovery; reward request remains usable',
    () async {
      await dashboard.refresh();
      final old = Completer<PlayerStats>();
      game.playerResponse = old.future;
      final load = dashboard.loadPlayer();
      game.playerResponse = null;
      expect(await dashboard.recover(now: today22), isTrue);
      old.complete(const PlayerStats(id: 'fixture', level: 1, xp: 100, hp: 1));
      await load;
      expect(dashboard.player.value!.hp, 100);
      expect(dashboard.player.loading, isFalse);
      await dashboard.loadRewards();
      expect(dashboard.rewards.value, 0);
    },
  );
  test(
    'uncertain recovery response reloads server state without repeating POST',
    () async {
      await dashboard.refresh();
      game.failAfterCommit = true;
      expect(await dashboard.recover(now: today22), isFalse);
      expect(dashboard.recoveryError, isNotNull);
      expect(dashboard.player.value!.recoveredToday(today22), isTrue);
      expect(await dashboard.recover(now: today22), isFalse);
      expect(game.posts, 1);
    },
  );
  test(
    'recovery guards double taps and ignores an old account response',
    () async {
      await dashboard.refresh();
      game.delayedRecovery = Completer<PlayerStats>();
      final recovery = dashboard.recover(now: today22);
      expect(await dashboard.recover(now: today22), isFalse);
      expect(game.posts, 1);
      auth.switchTo('second');
      await dashboard.refresh();
      game.delayedRecovery!.complete(
        const PlayerStats(
          id: 'fixture',
          level: 1,
          xp: 0,
          hp: 100,
          lastRecoveryDate: '2026-12-20',
        ),
      );
      expect(await recovery, isFalse);
      expect(dashboard.player.value!.id, 'second');
      expect(dashboard.player.value!.hp, 90);
      expect(dashboard.recoveryMessage, isNull);
    },
  );
  test('notification HTTP contract persists read state and complete preferences across providers', () async {
    bool read = false;
    var prefs = preferences22.toJson();
    final methods = <String>[];
    final transport = MockClient((request) async {
      expect(request.url.queryParameters, isEmpty);
      methods.add('${request.method} ${request.url.path}');
      if (request.url.path.endsWith('/read')) {
        read = true;
        expect(request.body, isEmpty);
        return http.Response('', 204);
      }
      if (request.url.path.endsWith('/unread-count')) {
        return http.Response(jsonEncode({'unreadCount': read ? 0 : 1}), 200);
      }
      if (request.url.path.endsWith('/preferences')) {
        if (request.method == 'PUT') {
          prefs = jsonDecode(request.body) as Map<String, dynamic>;
          expect(prefs.keys.toSet(), preferences22.toJson().keys.toSet());
          expect(prefs['timeZone'], 'America/Guayaquil');
          expect(prefs, isNot(contains('ownerId')));
        }
        return http.Response(jsonEncode(prefs), 200);
      }
      return http.Response(
        jsonEncode([
          {'id': 'one', 'message': 'Persistido', 'read': read},
        ]),
        200,
      );
    });
    final remote = NotificationsRepository(api: TrainingApi(client: transport));
    final first = NotificationsProvider(auth, repository: remote);
    await first.refreshInbox();
    await first.markRead(first.inbox.value!.single);
    first.dispose();
    final second = NotificationsProvider(auth, repository: remote);
    await second.refreshInbox();
    expect(second.inbox.value!.single.read, isTrue);
    expect(second.count.value, 0);
    await second.loadPreferences();
    final changed = ReminderPreferences.fromJson({
      ...preferences22.toJson(),
      'reminderTime': '19:30',
      'remindersEnabled': false,
    });
    expect(await second.savePreferences(changed), isTrue);
    await second.loadPreferences();
    expect(second.preferences.value!.reminderTime, '19:30');
    expect(second.preferences.value!.remindersEnabled, isFalse);
    expect(methods, contains('PUT /api/notifications/one/read'));
    second.dispose();
  });
  test('global unread count includes more than the 100 visible items and PUT is idempotent in UI', () async {
    repository.records['fixture'] = [
      for (var i = 0; i < 105; i++) message22('m$i'),
    ];
    await notifications.refreshInbox();
    expect(notifications.inbox.value, hasLength(100));
    expect(notifications.count.value, 105);
    await notifications.markRead(notifications.inbox.value!.first);
    expect(notifications.count.value, 104);
    await notifications.markRead(notifications.inbox.value!.first);
    expect(repository.writes, 1);
    await notifications.refreshInbox();
    expect(notifications.inbox.value!.first.read, isTrue);
  });
  test(
    'read failure preserves unread state; confirmed PUT wins over an old GET',
    () async {
      await notifications.refreshInbox();
      final item = notifications.inbox.value!.single;
      repository.failRead = true;
      await notifications.markRead(item);
      expect(notifications.inbox.value!.single.read, isFalse);
      expect(notifications.readErrors[item.id], isNotNull);
      repository.failRead = false;
      final stale = Completer<List<AthleteNotification>>();
      repository.delayedList = stale.future;
      final load = notifications.loadInbox();
      await notifications.markRead(item);
      stale.complete([item]);
      await load;
      expect(notifications.inbox.value!.single.read, isTrue);
      expect(notifications.count.value, 0);
    },
  );
  test('account switch clears inbox, count, preferences and pending read or save results', () async {
    await notifications.refreshInbox();
    await notifications.loadPreferences();
    repository.delayedRead = Completer<void>();
    repository.delayedSave = Completer<ReminderPreferences>();
    final read = notifications.markRead(notifications.inbox.value!.single);
    final save = notifications.savePreferences(preferences22);
    auth.switchTo('second');
    expect(notifications.inbox.value, isNull);
    expect(notifications.count.value, isNull);
    expect(notifications.preferences.value, isNull);
    repository.delayedRead!.complete();
    repository.delayedSave!.complete(preferences22);
    await read;
    expect(await save, isFalse);
    await notifications.refreshInbox();
    expect(notifications.inbox.value, isEmpty);
    expect(notifications.count.value, 0);
    expect(notifications.preferences.value, isNull);
    expect(notifications.marking, isEmpty);
  });
  test('count and list errors are independent and missing count never becomes zero', () async {
    repository.failList = true;
    await notifications.refreshInbox();
    expect(notifications.inbox.value, isNull);
    expect(notifications.count.value, 1);
    repository.failList = false;
    repository.failCount = true;
    await notifications.refreshInbox();
    expect(notifications.inbox.value, hasLength(1));
    expect(notifications.count.error, isNotNull);
    final invalid = NotificationsRepository(
      api: TrainingApi(
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
    );
    await expectLater(invalid.unreadCount(), throwsFormatException);
  });
  testWidgets(
    'athlete recovers once and daily status remains after reopening',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(athlete()));
      await tester.pumpAndSettle();
      final recover = find.text('Registrar recuperación (hasta +25 HP)');
      await reach22(tester, recover);
      await tester.tap(recover);
      await tester.pumpAndSettle();
      expect(game.posts, 1);
      expect(
        find.text('Ya registraste tu recuperación de hoy.'),
        findsOneWidget,
      );
      expect(find.text('100 / 100 HP'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(athlete()));
      await tester.pumpAndSettle();
      expect(
        find.text('Ya registraste tu recuperación de hoy.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'athlete opens inbox and persisted reading updates its unread badge on return',
    (tester) async {
      await tester.pumpWidget(app(athlete()));
      await tester.pumpAndSettle();
      await reach22(tester, find.text('Bandeja de avisos'));
      await tester.tap(find.text('Bandeja de avisos'));
      await tester.pumpAndSettle();
      expect(find.text('1 avisos sin leer'), findsOneWidget);
      await reach22(tester, find.text('Marcar como leída'));
      await tester.tap(find.text('Marcar como leída'));
      await tester.pumpAndSettle();
      expect(find.text('Leída'), findsOneWidget);
      expect(find.text('0 avisos sin leer'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await reach22(tester, find.text('Bandeja de avisos'));
      expect(find.text('0 avisos sin leer'), findsOneWidget);
      await tester.tap(find.text('Bandeja de avisos'));
      await tester.pumpAndSettle();
      expect(find.text('Leída'), findsOneWidget);
      expect(find.text('Marcar como leída'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'preferences validate time, retain edits after failure and persist on reopening',
    (tester) async {
      await tester.pumpWidget(app(const NotificationPreferencesScreen()));
      await tester.pumpAndSettle();
      await reach22(tester, find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), '99:00');
      await reach22(tester, find.text('Guardar preferencias'));
      await tester.tap(find.text('Guardar preferencias'));
      await tester.pumpAndSettle();
      expect(find.text('Usa una hora entre 00:00 y 23:59.'), findsOneWidget);
      expect(repository.saves, 0);
      await reach22(tester, find.byType(TextFormField), delta: -160);
      await tester.enterText(find.byType(TextFormField), '19:30');
      repository.failSave = true;
      await reach22(tester, find.text('Guardar preferencias'));
      await tester.tap(find.text('Guardar preferencias'));
      await tester.pumpAndSettle();
      expect(notifications.saveError, isNotNull);
      expect(find.text('19:30'), findsOneWidget);
      repository.failSave = false;
      await tester.ensureVisible(find.text('Guardar preferencias'));
      await tester.tap(find.text('Guardar preferencias'));
      await tester.pumpAndSettle();
      expect(repository.settings['fixture']!.reminderTime, '19:30');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const NotificationPreferencesScreen()));
      await tester.pumpAndSettle();
      expect(find.text('19:30'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('account switch drops unsaved preference and profile drafts', (
    tester,
  ) async {
    await tester.pumpWidget(app(const NotificationPreferencesScreen()));
    await tester.pumpAndSettle();
    await reach22(tester, find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), '22:00');
    auth.switchTo('second');
    await tester.pumpAndSettle();
    expect(find.text('22:00'), findsNothing);
    expect(find.text('08:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    profileRepo.values['second'] = const SportsProfile(goal: 'STRENGTH');
    await tester.pumpWidget(app(const SportsProfileScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Fuerza'), findsOneWidget);
    auth.switchTo('third');
    await tester.pumpAndSettle();
    expect(profiles.profile!.goal, isNull);
    expect(find.text('Fuerza'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'athlete edits the sporting profile and displays saved values after returning',
    (tester) async {
      await tester.pumpWidget(app(athlete()));
      await tester.pumpAndSettle();
      await reach22(tester, find.text('Mi perfil deportivo'));
      await tester.tap(find.text('Mi perfil deportivo'));
      await tester.pumpAndSettle();
      await reach22(tester, find.byType(DropdownButtonFormField<String>).first);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fuerza').last);
      await tester.pumpAndSettle();
      await reach22(tester, find.text('Guardar perfil'));
      await tester.tap(find.text('Guardar perfil'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await reach22(tester, find.text('Objetivo: Fuerza'));
      expect(profileRepo.values['fixture']!.goal, 'STRENGTH');
      expect(find.text('Objetivo: Fuerza'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('preferences confirm before discarding an unsaved draft', (
    tester,
  ) async {
    await tester.pumpWidget(app(athlete()));
    await tester.pumpAndSettle();
    await reach22(tester, find.text('Preferencias de avisos'));
    await tester.tap(find.text('Preferencias de avisos'));
    await tester.pumpAndSettle();
    await reach22(tester, find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), '21:00');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hay cambios sin guardar'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(find.text('21:00'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationPreferencesScreen), findsNothing);
    expect(repository.settings['fixture'], isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('notification routes require login using the real router', (
    tester,
  ) async {
    auth.switchTo(null);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              for (final route in [
                AppRoutes.notifications,
                AppRoutes.notificationPreferences,
              ]) {
                expect(
                  AppRouter.generate(
                    context,
                    RouteSettings(name: route),
                  ).settings.name,
                  AppRoutes.login,
                );
              }
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
