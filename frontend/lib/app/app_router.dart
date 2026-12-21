import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/notifications/presentation/notifications_screen.dart';
import '../features/notifications/presentation/notification_preferences_screen.dart';
import '../features/advanced_statistics/presentation/statistics_screen.dart';
import '../features/achievements/presentation/achievements_screen.dart';
import '../features/athlete_profile/presentation/sports_profile_screen.dart';

import '../core/navigation/app_routes.dart';
import '../features/ai_chat/presentation/ai_chat_screen.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/quests/presentation/create_quest_screen.dart';
import '../features/quests/presentation/quests_screen.dart';
import '../features/rpg_engine/presentation/screens/athlete_screen.dart';
import '../features/rpg_engine/presentation/screens/home_screen.dart';
import '../features/rpg_engine/presentation/screens/progress_screen.dart';

class AppRouter {
  AppRouter._();

  static Route<dynamic> generate(BuildContext context, RouteSettings settings) {
    final name = settings.name ?? AppRoutes.login;

    if (name == AppRoutes.createQuest) {
      final authenticated = context.read<AuthProvider>().currentUser != null;

      return MaterialPageRoute<bool>(
        settings: authenticated
            ? settings
            : const RouteSettings(name: AppRoutes.login),
        builder: (_) =>
            authenticated ? const CreateQuestScreen() : const LoginScreen(),
      );
    }

    final public = name == '/' || name == AppRoutes.login;

    if (!public && context.read<AuthProvider>().currentUser == null) {
      return MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.login),
        builder: (_) => const LoginScreen(),
      );
    }

    final Widget screen = switch (name) {
      '/' || AppRoutes.login => const LoginScreen(),
      AppRoutes.home => const HomeScreen(),
      AppRoutes.quests => const QuestsScreen(),
      AppRoutes.advancedStatistics => const StatisticsScreen(),
      AppRoutes.progress => const ProgressScreen(),
      AppRoutes.notifications => const NotificationsScreen(),
      AppRoutes.notificationPreferences =>
        const NotificationPreferencesScreen(),
      AppRoutes.athlete => const AthleteScreen(),
      AppRoutes.achievements => const AchievementsScreen(),
      AppRoutes.sportsProfile => const SportsProfileScreen(),
      AppRoutes.aiChat => const AiChatScreen(),
      AppRoutes.createQuest => const CreateQuestScreen(),
      AppRoutes.history => const QuestsScreen(history: true),
      _ => const Scaffold(body: Center(child: Text('Pantalla no disponible'))),
    };

    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => screen,
    );
  }
}
