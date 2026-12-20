import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/navigation/app_routes.dart';
import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/widgets/lift_theme.dart';
import '../../../achievements/data/achievements_repository.dart';
import '../../../achievements/presentation/achievements_screen.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/rpg_provider.dart';

class AthleteScreen extends StatelessWidget {
  final AchievementsRepository? achievementsRepository;
  const AthleteScreen({super.key, this.achievementsRepository});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final rpg = context.watch<RpgProvider>();
    final user = auth.currentUser;
    final player = rpg.player;

    return Theme(
      data: LiftTheme.data,
      child: Scaffold(
        appBar: AppBar(title: const Text('Atleta')),
        bottomNavigationBar: const CustomNavBar(currentIndex: 3),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LiftPanel(
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 26,
                            backgroundColor: LiftTheme.elevated,
                            foregroundColor: LiftTheme.accent,
                            child: Icon(Icons.person_outline_rounded, size: 28),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.username ?? 'Atleta',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (player.id.isNotEmpty)
                                  Text(
                                    '${player.rank} · Nivel ${player.level}',
                                    style: const TextStyle(
                                      color: LiftTheme.accent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (player.id.isEmpty)
                      rpg.isLoading
                          ? const LinearProgressIndicator()
                          : LiftNotice(
                              icon: Icons.info_outline,
                              message:
                                  rpg.lastMessage ??
                                  'Aún no hay estadísticas del atleta.',
                              onRetry: user == null
                                  ? null
                                  : () => rpg.loadPlayer(user.id),
                            )
                    else ...[
                      LiftPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.favorite_outline,
                                  color: LiftTheme.health,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Salud',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${player.hp} / 100 HP',
                                  style: const TextStyle(
                                    color: LiftTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: (player.hp / 100).clamp(0, 1).toDouble(),
                              semanticsLabel: 'Salud',
                              color: LiftTheme.health,
                              backgroundColor: LiftTheme.elevated,
                              minHeight: 7,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            const SizedBox(height: 12),
                            if (player.hp >= 100)
                              const Text(
                                'Tu salud está al máximo.',
                                style: TextStyle(color: LiftTheme.muted),
                              )
                            else
                              OutlinedButton.icon(
                                onPressed: rpg.isLoading ? null : rpg.recover,
                                icon: const Icon(Icons.favorite_outline),
                                label: Text(
                                  rpg.isLoading
                                      ? 'Registrando…'
                                      : 'Registrar recuperación (+25 HP)',
                                ),
                              ),
                            if (rpg.lastMessage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                rpg.lastMessage!,
                                style: const TextStyle(color: LiftTheme.muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      LiftPanel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(
                                Icons.local_fire_department_outlined,
                              ),
                              title: const Text('Racha de días'),
                              subtitle: Text(
                                'Mejor · ${player.bestStreakDays} ${player.bestStreakDays == 1 ? 'día' : 'días'}',
                              ),
                              trailing: Text(
                                '${player.streakDays} ${player.streakDays == 1 ? 'día' : 'días'}',
                              ),
                            ),
                            const Divider(height: 1, indent: 16, endIndent: 16),
                            ListTile(
                              leading: const Icon(Icons.date_range_outlined),
                              title: const Text('Racha semanal'),
                              subtitle: Text(
                                'Mejor · ${player.bestStreakWeeks} ${player.bestStreakWeeks == 1 ? 'semana' : 'semanas'}',
                              ),
                              trailing: Text(
                                '${player.streakWeeks} ${player.streakWeeks == 1 ? 'semana' : 'semanas'}',
                              ),
                            ),
                            const Divider(height: 1, indent: 16, endIndent: 16),
                            ListTile(
                              leading: const Icon(Icons.emoji_events_outlined),
                              title: const Text('Récords personales'),
                              trailing: Text('${player.totalPersonalRecords}'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    LiftPanel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: const Icon(Icons.history),
                        title: const Text('Historial de entrenamientos'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            Navigator.pushNamed(context, AppRoutes.history),
                      ),
                    ),
                    const SizedBox(height: 16),
                    LiftPanel(
                      child: ListTile(
                        leading: const Icon(Icons.tune),
                        title: const Text('Mi perfil deportivo'),
                        subtitle: const Text(
                          'Objetivo, experiencia y preferencias',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.sportsProfile,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    AchievementOverview(repository: achievementsRepository),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      icon: const Icon(Icons.logout),
                      label: const Text('Cerrar sesión'),
                      onPressed: auth.isLoading
                          ? null
                          : () async {
                              try {
                                await auth.logout();
                              } catch (_) {
                                // AuthProvider clears the local session even if the server is unavailable.
                              }
                              rpg.clear();
                              if (!context.mounted) return;
                              Navigator.pushNamedAndRemoveUntil(
                                context,
                                AppRoutes.login,
                                (_) => false,
                              );
                            },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
