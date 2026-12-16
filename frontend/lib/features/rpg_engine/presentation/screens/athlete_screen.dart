import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/rpg_provider.dart';

class AthleteScreen extends StatelessWidget {
  const AthleteScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final rpg = context.watch<RpgProvider>();
    final player = rpg.player;
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E2C),
      appBar: AppBar(
        title: const Text('Atleta'),
        backgroundColor: const Color(0xFF2D2D44),
        foregroundColor: Colors.white,
      ),
      bottomNavigationBar: const CustomNavBar(currentIndex: 3),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const CircleAvatar(
            radius: 40,
            child: Icon(Icons.person_outline, size: 44),
          ),
          const SizedBox(height: 16),
          Text(
            auth.currentUser?.username ?? 'Atleta',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            '${player.rank} · Nivel ${player.level}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.favorite_outline),
                  title: const Text('Salud'),
                  trailing: Text('${player.hp} / 100 HP'),
                ),
                ListTile(
                  leading: const Icon(Icons.local_fire_department),
                  title: const Text('Racha de cumplimiento'),
                  subtitle: Text('Mejor: ${player.bestStreakDays} días'),
                  trailing: Text('${player.streakDays} días'),
                ),
                ListTile(
                  leading: const Icon(Icons.event_available),
                  title: const Text('Racha semanal'),
                  subtitle: Text('Mejor: ${player.bestStreakWeeks} semanas'),
                  trailing: Text('${player.streakWeeks} semanas'),
                ),
                ListTile(
                  leading: const Icon(Icons.emoji_events_outlined),
                  title: const Text('Récords personales'),
                  trailing: Text('${player.totalPersonalRecords}'),
                ),
              ],
            ),
          ),
          ListTile(
            textColor: Colors.white,
            iconColor: Colors.white70,
            leading: const Icon(Icons.history),
            title: const Text('Historial de entrenamientos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, AppRoutes.history),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: rpg.isLoading || player.id.isEmpty
                ? null
                : () => rpg.recover(),
            icon: const Icon(Icons.favorite_outline),
            label: const Text('Registrar recuperación (+25 HP)'),
          ),
          if (rpg.lastMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                rpg.lastMessage!,
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
            onPressed: auth.isLoading
                ? null
                : () async {
                    try {
                      await auth.logout();
                    } catch (_) {
                      /* The provider clears the local session even when the server is unavailable. */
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
    );
  }
}
