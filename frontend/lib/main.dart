import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/app_router.dart';
import 'features/athlete_profile/presentation/sports_profile_provider.dart';
import 'core/network/connection_diagnostics.dart';
import 'core/widgets/lift_theme.dart';
import 'features/ai_chat/presentation/ai_chat_provider.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/notifications/presentation/notifications_provider.dart';
import 'features/rpg_engine/presentation/providers/rpg_provider.dart';
import 'features/rpg_engine/presentation/providers/sports_dashboard_provider.dart';

void main() {
  if (kDebugMode) unawaited(checkBackendConnection());

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => RpgProvider()),
        ChangeNotifierProvider(
          create: (context) =>
              NotificationsProvider(context.read<AuthProvider>()),
        ),
        ChangeNotifierProvider(
          create: (context) =>
              SportsDashboardProvider(context.read<AuthProvider>()),
        ),
        ChangeNotifierProvider(
          create: (context) =>
              SportsProfileProvider(context.read<AuthProvider>()),
        ),
        ChangeNotifierProvider(
          create: (context) => AiChatProvider(
            context.read<AuthProvider>(),
            profiles: context.read<SportsProfileProvider>(),
          ),
        ),
      ],
      child: const LevelAndLiftApp(),
    ),
  );
}

class LevelAndLiftApp extends StatelessWidget {
  const LevelAndLiftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Level & Lift',
      debugShowCheckedModeBanner: false,
      theme: LiftTheme.data,
      builder: (context, child) =>
          ColoredBox(color: LiftTheme.background, child: child),
      onGenerateRoute: (settings) => AppRouter.generate(context, settings),
    );
  }
}
