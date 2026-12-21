import 'package:flutter/material.dart';

import '../../../../core/widgets/lift_theme.dart';
import '../../data/home_dashboard_repository.dart';

class WeeklyActivityChart extends StatelessWidget {
  const WeeklyActivityChart({
    super.key,
    required this.start,
    required this.today,
    required this.days,
  });

  final DateTime start;
  final DateTime today;
  final List<WeeklyDay> days;

  static const labels = ['Lu', 'Ma', 'Mi', 'Ju', 'Vi', 'Sá', 'Do'];

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var index = 0; index < 7; index++) ...[
        if (index > 0) const SizedBox(width: 4),
        Expanded(child: _day(index)),
      ],
    ],
  );

  Widget _day(int index) {
    final date = DateTime(start.year, start.month, start.day + index);
    final first = DateUtils.isSameDay(date, today);
    final day = days[index];
    final (icon, tone, state) = switch (day) {
      WeeklyDay(:final planned, :final completed)
          when planned > 0 && completed == planned =>
        (Icons.check_rounded, LiftTheme.accent, 'Completado'),
      WeeklyDay(:final completed) when completed > 0 => (
        Icons.timelapse_rounded,
        LiftTheme.amber,
        'En progreso',
      ),
      WeeklyDay(:final planned) when planned > 0 => (
        Icons.schedule_rounded,
        LiftTheme.amber,
        'Pendiente',
      ),
      WeeklyDay(:final paused) when paused > 0 => (
        Icons.pause_rounded,
        LiftTheme.accent,
        'Pausa programada',
      ),
      WeeklyDay(:final cancelled) when cancelled > 0 => (
        Icons.close_rounded,
        LiftTheme.muted,
        'Cancelado',
      ),
      _ => (Icons.remove_rounded, LiftTheme.muted, 'Sin sesión'),
    };
    final label =
        '${LiftTheme.date(date)}${first ? ', hoy' : ''} · $state'
        '${day.planned > 0 ? ' · ${day.completed} de ${day.planned}' : ''}';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: first ? const Color(0xFF40305C) : const Color(0xFF242036),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: first ? LiftTheme.violet : LiftTheme.line,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      labels[index],
                      style: const TextStyle(
                        color: LiftTheme.muted,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    child: Text(
                      '${date.day}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Icon(icon, color: tone, size: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
