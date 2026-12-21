import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/navigation/app_routes.dart';
import '../../../../core/presentation/ai_response_text.dart';
import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/widgets/lift_theme.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/home_dashboard_repository.dart';
import '../providers/sports_dashboard_provider.dart';
import '../widgets/game_status_panel.dart';
import '../widgets/sports_progress_panel.dart';
import '../widgets/weekly_activity_chart.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.dashboard, this.now});

  final SportsDashboardProvider? dashboard;
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SportsDashboardProvider? _dashboardState;
  bool _ownsState = false;
  SportsDashboardProvider get _state => _dashboardState!;
  DateTime get _today =>
      widget.now?.call() ??
      DateTime.now().toUtc().subtract(const Duration(hours: 5));
  DateTime get _weekStart {
    final date = _today;
    return DateTime(date.year, date.month, date.day - date.weekday + 1);
  }

  bool get _loading => _state.progress.routineList.loading;
  Future<void> _load() => _state.refresh();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dashboardState != null) return;
    _dashboardState =
        widget.dashboard ?? context.read<SportsDashboardProvider?>();
    if (_dashboardState == null) {
      _ownsState = true;
      _dashboardState = SportsDashboardProvider(context.read<AuthProvider>());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    if (_ownsState) _state.dispose();
    super.dispose();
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _state,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final username =
        context.watch<AuthProvider>().currentUser?.username ?? 'Atleta';
    final quests = _state.progress.routineList;
    final dashboard = quests.value == null
        ? null
        : HomeDashboardData.fromQuests(quests.value!, _weekStart);
    final suggestion = _state.progress.suggestions.firstOrNull;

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
                      _weeklyCard(dashboard),
                      if (quests.problem != null) ...[
                        const SizedBox(height: 10),
                        LiftNotice(
                          icon: Icons.cloud_off_outlined,
                          message: dashboard == null
                              ? 'No se pudo cargar el avance semanal.'
                              : 'No se pudo actualizar. Se muestran los últimos datos.',
                          onRetry: _state.progress.loadQuests,
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _go(AppRoutes.quests),
                        icon: const Icon(Icons.assignment_outlined, size: 20),
                        label: const Text('Ver misiones'),
                      ),
                      const SizedBox(height: 16),
                      SportsProgressPanel(
                        dashboard: _state,
                        onPlanning: () => _go(AppRoutes.progress),
                      ),
                      const SizedBox(height: 16),
                      GameStatusPanel(dashboard: _state),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.pushNamed(
                          context,
                          AppRoutes.advancedStatistics,
                        ),
                        icon: const Icon(Icons.query_stats),
                        label: const Text(
                          'Comparativa e historial por ejercicio',
                        ),
                      ),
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
                            if (_state.progress.overview.loading)
                              const LinearProgressIndicator(
                                semanticsLabel: 'Cargando sugerencias',
                              ),
                            if (suggestion != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                aiResponseText('${suggestion['title']}'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                            ] else
                              const SizedBox(height: 9),
                            Text(
                              suggestion != null
                                  ? aiResponseText(
                                      '${suggestion['recommendation']}',
                                    )
                                  : _state.progress.overview.problem != null ||
                                        _state.progress.data['aiAvailable'] ==
                                            false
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

  Widget _weeklyCard(HomeDashboardData? dashboard) => Container(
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
