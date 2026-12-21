import 'package:flutter/material.dart';

import '../../../../core/widgets/lift_theme.dart';
import '../providers/sports_dashboard_provider.dart';

class GameStatusPanel extends StatelessWidget {
  const GameStatusPanel({super.key, required this.dashboard});
  final SportsDashboardProvider dashboard;
  @override
  Widget build(BuildContext context) {
    final state = dashboard.player;
    final player = state.value;
    final rewards = dashboard.rewards;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiftPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'XP y salud',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              if (state.loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Cargando gamificación',
                ),
              if (state.problem != null)
                LiftNotice(
                  icon: Icons.cloud_off_outlined,
                  message: player == null ? 'Gamificación no está disponible.' : 'No se pudo actualizar gamificación. Se muestran los últimos datos.',
                  onRetry: dashboard.loadPlayer,
                ),
              if (player != null) ...[
                const SizedBox(height: 10),
                Text('Nivel ${player.level} · ${player.rank}'),
                const SizedBox(height: 10),
                Text('${player.xp} / ${player.level * 1000} XP'),
                LinearProgressIndicator(
                  value: (player.xp / (player.level * 1000))
                      .clamp(0, 1)
                      .toDouble(),
                  semanticsLabel: 'Experiencia',
                ),
                const SizedBox(height: 10),
                Text('${player.hp} / 100 HP'),
                LinearProgressIndicator(
                  value: (player.hp / 100).clamp(0, 1).toDouble(),
                  color: LiftTheme.health,
                  semanticsLabel: 'Salud',
                ),
              ] else if (!state.loading && state.problem == null)
                const Text('Aún no hay datos de gamificación.'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LiftPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Recompensas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              if (rewards.loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Consultando recompensas',
                ),
              if (rewards.problem != null)
                LiftNotice(
                  icon: Icons.sync_problem,
                  message: rewards.value == null
                      ? 'No se pudo consultar el estado de recompensas.'
                      : 'El estado de recompensas no se pudo actualizar. Se muestra la última consulta.',
                  onRetry: dashboard.refresh,
                ),
              if (rewards.value case final int count) ...[
                const SizedBox(height: 8),
                Text(
                  count == 0
                      ? 'Sin recompensas pendientes'
                      : 'Recompensas en proceso: $count',
                  style: TextStyle(
                    color: count > 0 ? LiftTheme.amber : LiftTheme.muted,
                  ),
                ),
                if (count > 0) ...[
                  const Text(
                    'XP, récords y logros se actualizan cuando se liquida el cierre de la sesión.',
                  ),
                  TextButton.icon(
                    onPressed: dashboard.refresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Comprobar recompensas'),
                  ),
                ],
              ] else if (!rewards.loading && rewards.problem == null)
                const Text('Estado de recompensas sin consultar.'),
            ],
          ),
        ),
      ],
    );
  }
}
