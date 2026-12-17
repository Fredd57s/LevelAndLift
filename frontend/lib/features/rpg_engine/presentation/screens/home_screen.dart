import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/navigation/app_routes.dart';
import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/widgets/lift_theme.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/home_dashboard_repository.dart';
import '../../domain/player_stats.dart';
import '../providers/rpg_provider.dart';
import '../widgets/weekly_activity_chart.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.dashboardRepository, this.now});

  final HomeDashboardRepository? dashboardRepository;
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _repository =
      widget.dashboardRepository ?? HomeDashboardRepository();
  HomeDashboardData? _dashboard;
  String? _user;
  bool _loadFailed = false;
  bool _loading = false;
  DateTime get _today => widget.now?.call() ?? DateTime.now();
  DateTime get _weekStart {
    final date = _today;
    return DateTime(date.year, date.month, date.day - date.weekday + 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = context.watch<AuthProvider>().currentUser?.id;
    if (user != _user) {
      _user = user;
      _dashboard = null;
      _loading = false;
      _loadFailed = false;
      if (user != null) _load();
    }
  }

  Future<void> _load() async {
    final user = _user;
    if (user == null || _loading) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final data = await _repository.load(_weekStart);
      if (mounted && user == _user) setState(() => _dashboard = data);
    } catch (_) {
      if (mounted && user == _user) setState(() => _loadFailed = true);
    } finally {
      if (mounted && user == _user) setState(() => _loading = false);
    }
  }

  void _go(String route) =>
      Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);

  String get _weekLabel {
    final start = _weekStart;
    final end = DateTime(start.year, start.month, start.day + 6);
    if (start.month == end.month) return '${start.day}–${LiftTheme.date(end)}';
    return '${LiftTheme.date(start)} – ${LiftTheme.date(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<RpgProvider>().player;
    final username =
        context.watch<AuthProvider>().currentUser?.username ?? 'Atleta';
    final dashboard = _dashboard;
    final suggestion = dashboard?.suggestions?.firstOrNull;

    return Theme(
      data: LiftTheme.data,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              Image.asset('assets/images/logo.png', width: 25, height: 26),
              const SizedBox(width: 7),
              const Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'Level'),
                      TextSpan(
                        text: '&',
                        style: TextStyle(color: LiftTheme.violet),
                      ),
                      TextSpan(text: 'Lift'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LiftTheme.display,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: () => _go(AppRoutes.athlete),
                icon: const Icon(Icons.person_outline_rounded, size: 19),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 78),
                  child: Text(
                    username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: const CustomNavBar(currentIndex: 0),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _weeklyCard(dashboard, player),
                      if (_loadFailed) ...[
                        const SizedBox(height: 10),
                        LiftNotice(
                          icon: Icons.cloud_off_outlined,
                          message: dashboard == null
                              ? 'No se pudo cargar el avance semanal.'
                              : 'No se pudo actualizar. Se muestran los últimos datos.',
                          onRetry: _load,
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _go(AppRoutes.quests),
                        icon: const Icon(Icons.assignment_outlined, size: 20),
                        label: const Text('Ver misiones'),
                      ),
                      const SizedBox(height: 16),
                      _PlayerPanel(player: player),
                      const SizedBox(height: 16),
                      LiftPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome,
                                  color: LiftTheme.accent,
                                  size: 20,
                                ),
                                SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'Sugerencias de IA',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (suggestion != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                '${suggestion['title']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                            ] else
                              const SizedBox(height: 9),
                            Text(
                              suggestion != null
                                  ? '${suggestion['recommendation']}'
                                  : dashboard?.suggestionsUnavailable == true
                                  ? 'La sección de sugerencias no está disponible en este momento.'
                                  : 'Solicita una sugerencia para tu rutina en Progreso.',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LiftTheme.muted,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            TextButton.icon(
                              onPressed: () => _go(AppRoutes.progress),
                              icon: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 17,
                              ),
                              label: const Text('Ver sugerencias'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weeklyCard(
    HomeDashboardData? dashboard,
    PlayerStats player,
  ) => Container(
    key: const ValueKey('weekly-card'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF35254F), Color(0xFF251D38), Color(0xFF211D31)],
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFF5C477B)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _weekLabel,
          style: const TextStyle(
            color: LiftTheme.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Avance semanal',
          style: TextStyle(
            color: LiftTheme.text,
            fontFamily: LiftTheme.display,
            fontSize: 35,
            height: 1.05,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 13),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (dashboard != null)
              Text(
                dashboard.planned == 0
                    ? 'Sin sesiones activas esta semana'
                    : '${dashboard.completed} de ${dashboard.planned} sesiones completadas',
                style: const TextStyle(
                  color: LiftTheme.text,
                  fontWeight: FontWeight.w600,
                ),
              )
            else
              Text(
                _loading
                    ? 'Cargando tu planificación…'
                    : 'Sin datos de la semana',
                style: const TextStyle(color: LiftTheme.muted),
              ),
            if (player.id.isNotEmpty)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: LiftTheme.elevated,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_outlined,
                        size: 16,
                        color: LiftTheme.amber,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Racha · ${player.streakDays} ${player.streakDays == 1 ? 'día' : 'días'}',
                        style: const TextStyle(
                          color: LiftTheme.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (dashboard != null) ...[
          const SizedBox(height: 13),
          WeeklyActivityChart(
            start: _weekStart,
            today: _today,
            days: dashboard.days,
          ),
        ],
        if (_loading) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(),
        ],
      ],
    ),
  );
}

class _PlayerPanel extends StatelessWidget {
  const _PlayerPanel({required this.player});
  final PlayerStats player;

  @override
  Widget build(BuildContext context) {
    final xpTarget = player.level > 0 ? player.level * 1000 : 1000;
    return LiftPanel(
      child: player.id.isEmpty
          ? const Text('Las estadísticas del atleta aún no están disponibles.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nivel ${player.level}',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                _meter(
                  'Experiencia',
                  '${player.xp} / $xpTarget XP',
                  player.xp / xpTarget,
                  LiftTheme.violet,
                ),
                const SizedBox(height: 13),
                _meter(
                  'Salud',
                  '${player.hp} / 100 HP',
                  player.hp / 100,
                  LiftTheme.health,
                ),
              ],
            ),
    );
  }

  Widget _meter(String label, String value, double fraction, Color color) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: LiftTheme.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: fraction.clamp(0, 1).toDouble(),
            semanticsLabel: label,
            minHeight: 7,
            borderRadius: BorderRadius.circular(10),
            backgroundColor: LiftTheme.elevated,
            color: color,
          ),
        ],
      );
}
