import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/navigation/app_routes.dart';
import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../data/achievements_repository.dart';
import '../domain/achievement.dart';
import 'achievements_provider.dart';

class AchievementOverview extends StatelessWidget {
  final AchievementsRepository? repository;
  const AchievementOverview({super.key, this.repository});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(context.watch<AuthProvider>().currentUser?.id),
    create: (context) => AchievementsProvider(
      context.read<AuthProvider>(),
      repository: repository,
    )..load(),
    child: Consumer<AchievementsProvider>(
      builder: (context, provider, _) => LiftPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.workspace_premium_outlined,
                  color: LiftTheme.accent,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Logros',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                if (provider.summary != null)
                  Text(
                    '${provider.summary!.unlocked} / ${provider.summary!.total}',
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (provider.loading)
              const LinearProgressIndicator()
            else if (provider.error != null)
              _Failure(provider: provider)
            else if (provider.summary != null) ...[
              LinearProgressIndicator(
                value: (provider.summary!.percentage / 100)
                    .clamp(0, 1)
                    .toDouble(),
                semanticsLabel: 'Progreso de logros',
              ),
              const SizedBox(height: 8),
              Text(
                '${provider.summary!.percentage}% de insignias desbloqueadas',
                style: const TextStyle(color: LiftTheme.muted),
              ),
            ] else
              const Text('Inicia sesión para consultar tus logros.'),
            TextButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.achievements).then((
                    _,
                  ) {
                    if (context.mounted) provider.load();
                  }),
              icon: const Icon(Icons.chevron_right),
              label: const Text('Ver logros'),
            ),
          ],
        ),
      ),
    ),
  );
}

class AchievementsScreen extends StatelessWidget {
  final AchievementsRepository? repository;
  const AchievementsScreen({super.key, this.repository});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(context.watch<AuthProvider>().currentUser?.id),
    create: (context) => AchievementsProvider(
      context.read<AuthProvider>(),
      repository: repository,
    )..load(),
    child: Theme(
      data: LiftTheme.data,
      child: Scaffold(
        appBar: AppBar(title: const Text('Mis logros')),
        bottomNavigationBar: const CustomNavBar(
          currentIndex: 3,
          isTopLevel: false,
        ),
        body: Consumer<AchievementsProvider>(
          builder: (context, provider, _) {
            final summary = provider.summary;
            if (summary == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: provider.loading
                      ? const CircularProgressIndicator()
                      : _Failure(provider: provider),
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: provider.load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    '${summary.unlocked} de ${summary.total} insignias · ${summary.percentage}%',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Cada insignia reconoce un hito confirmado. Puedes consultar la condición de todas, incluso las pendientes.',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Fechas en ${summary.timeZone}',
                    style: const TextStyle(color: LiftTheme.muted),
                  ),
                  if (provider.error != null) _Failure(provider: provider),
                  const SizedBox(height: 16),
                  ...summary.achievements.map(
                    (badge) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _BadgeCard(badge: badge),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _Failure extends StatelessWidget {
  final AchievementsProvider provider;
  const _Failure({required this.provider});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        provider.error ?? 'Inicia sesión para consultar tus logros.',
        textAlign: TextAlign.center,
      ),
      TextButton(
        onPressed: provider.loading ? null : provider.load,
        child: const Text('Actualizar logros'),
      ),
    ],
  );
}

class _BadgeCard extends StatelessWidget {
  final AchievementBadge badge;
  const _BadgeCard({required this.badge});
  @override
  Widget build(BuildContext context) {
    final icon = switch (badge.code) {
      'FIRST_MISSION' => Icons.flag_outlined,
      'FIRST_RECORD' => Icons.emoji_events_outlined,
      'CONSISTENCY_7' => Icons.local_fire_department_outlined,
      _ => Icons.replay_circle_filled_outlined,
    };
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                badge.unlocked ? icon : Icons.lock_outline,
                color: badge.unlocked ? LiftTheme.accent : LiftTheme.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  badge.title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(badge.description),
          const SizedBox(height: 12),
          Text(
            'Condición: ${badge.condition}',
            key: ValueKey('condition-${badge.code}'),
          ),
          const SizedBox(height: 12),
          if (badge.unlocked)
            Text(
              'Desbloqueado el ${badge.dateLabel}',
              style: const TextStyle(color: LiftTheme.accent),
            )
          else ...[
            const Text('Pendiente', style: TextStyle(color: LiftTheme.muted)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: badge.progress),
            const SizedBox(height: 4),
            Text('${badge.current} / ${badge.target}'),
          ],
        ],
      ),
    );
  }
}
