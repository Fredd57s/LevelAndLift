import 'package:flutter/material.dart';

import '../../../../core/widgets/lift_theme.dart';
import '../providers/sports_dashboard_provider.dart';

class SportsProgressPanel extends StatelessWidget {
  const SportsProgressPanel({
    super.key,
    required this.dashboard,
    required this.onPlanning,
  });
  final SportsDashboardProvider dashboard;
  final VoidCallback onPlanning;
  @override
  Widget build(BuildContext context) {
    final state = dashboard.progress.overview;
    final data = state.value;
    final compliance = data?['compliance'] as Map<String, dynamic>?;
    final today = data?['today'] as String?;
    final pauses = (data?['pauses'] as List? ?? [])
        .whereType<Map<String, dynamic>>();
    final paused =
        today != null &&
        pauses.any(
          (p) =>
              '${p['start']}'.compareTo(today) <= 0 &&
              (p['end'] == null || '${p['end']}'.compareTo(today) >= 0),
        );
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Rachas y objetivo semanal',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (state.loading)
            const LinearProgressIndicator(semanticsLabel: 'Cargando progreso'),
          if (state.problem != null)
            LiftNotice(
              icon: Icons.cloud_off_outlined,
              message: data == null ? 'Progreso no está disponible.' : 'Progreso no se pudo actualizar. Se muestran los últimos datos.',
              onRetry: dashboard.progress.loadOverview,
            ),
          if (compliance != null) ...[
            const SizedBox(height: 8),
            Text('Racha · ${compliance['currentDays'] ?? '—'} días'),
            Text(
              'Racha semanal · ${compliance['currentWeeks'] ?? '—'} semanas',
            ),
            if (compliance['plannedDaysThisWeek'] case final num planned)
              Text(
                planned == 0
                    ? 'Aún no hay días planificados'
                    : '${compliance['completedDaysThisWeek'] ?? '—'} de $planned días cumplidos',
              ),
          ] else if (!state.loading && state.problem == null)
            const Text('Aún no hay datos de progreso.'),
          if (today != null) ...[
            const SizedBox(height: 8),
            Text(
              paused
                  ? 'Tu planificación está pausada.'
                  : 'Planificación activa',
              style: TextStyle(
                color: paused ? LiftTheme.amber : LiftTheme.muted,
              ),
            ),
          ],
          TextButton.icon(
            onPressed: onPlanning,
            icon: const Icon(Icons.calendar_month),
            label: const Text('Gestionar planificación'),
          ),
        ],
      ),
    );
  }
}
