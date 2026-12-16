import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/home_dashboard_repository.dart';
import '../providers/rpg_provider.dart';
import '../widgets/weekly_activity_chart.dart';

const _background = Color(0xFF211F2E);
const _panel = Color(0xFF11040F);
const _display = 'HomeDisplay';

class HomeScreen extends StatefulWidget {
  final HomeDashboardRepository? dashboardRepository;
  final DateTime Function()? now;
  const HomeScreen({super.key, this.dashboardRepository, this.now});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeDashboardRepository _repository =
      widget.dashboardRepository ?? HomeDashboardRepository();
  HomeDashboardData _dashboard = const HomeDashboardData();
  String? _loadedUser;
  String? _error;
  bool _loading = false;
  DateTime get _today => widget.now?.call() ?? DateTime.now();
  DateTime get _weekStart {
    final now = _today;
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = context.read<RpgProvider>().player.id;
    if (user.isNotEmpty && user != _loadedUser) {
      _loadedUser = user;
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repository.load(_weekStart);
      if (mounted) setState(() => _dashboard = data);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No se pudo actualizar el resumen. Desliza para reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _go(String route) =>
      Navigator.pushNamedAndRemoveUntil(context, route, (_) => false);
  void _showPlan({required bool credits}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF2D2D44),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                credits ? 'Créditos de IA' : 'Level&Lift Premium',
                style: const TextStyle(
                  fontFamily: _display,
                  fontSize: 28,
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Las opciones de planes y compra de créditos estarán disponibles próximamente. Puedes consultar tus sugerencias actuales en Progreso.',
                style: TextStyle(color: Colors.white70, height: 1.5),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _go(AppRoutes.progress);
                },
                child: const Text('Ver mis sugerencias'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _weekLabel {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    String date(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}-${months[d.month - 1]}';
    final end = _weekStart.add(const Duration(days: 6));
    return '${date(_weekStart)} / ${date(end)} ${end.year}';
  }

  @override
  Widget build(BuildContext context) {
    final rpg = context.watch<RpgProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final player = rpg.player;
    final xpTarget = player.level > 0 ? player.level * 1000 : 1000;
    final exercise = _dashboard.stagnatedExercises.firstOrNull;
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFF14131D),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 60,
        titleSpacing: 12,
        title: Row(
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 24,
              height: 27,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 5),
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Level'),
                  TextSpan(
                    text: '&',
                    style: TextStyle(color: Color(0xFF8C4AFF)),
                  ),
                  TextSpan(text: 'Lift'),
                ],
              ),
              style: TextStyle(
                fontFamily: _display,
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
        actions: [
          InkWell(
            onTap: () => _go(AppRoutes.athlete),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.only(right: 20, left: 8),
              child: Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 105),
                    child: Text(
                      'Bienvenido,\n${user?.username ?? 'Atleta'}',
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: _display,
                        fontSize: 12,
                        height: 1.05,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const CircleAvatar(
                    radius: 12,
                    backgroundColor: Color(0xFFFF935B),
                    child: Icon(
                      Icons.sports_gymnastics,
                      size: 20,
                      color: Color(0xFF29486E),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const CustomNavBar(
        currentIndex: 0,
        referenceStyle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: const Color(0xFFAA43E7),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 29, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      key: const ValueKey('weekly-card'),
                      padding: const EdgeInsets.fromLTRB(18, 13, 18, 19),
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .18),
                            blurRadius: 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Avance Semanal',
                            style: TextStyle(
                              fontFamily: _display,
                              fontSize: 33,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Gimnasta Nivel ${player.level}',
                            style: const TextStyle(
                              fontSize: 20,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _weekLabel,
                                  style: const TextStyle(
                                    fontFamily: _display,
                                    fontSize: 12,
                                    color: Color(0xFFD4CCD5),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF4D1265),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  'Racha: ${player.streakDays} días',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          WeeklyActivityChart(
                            workouts: _dashboard.workoutsByDay,
                          ),
                          const SizedBox(height: 12),
                          _StatBar(
                            label: 'HP (Salud)',
                            value: player.hp / 100,
                            color: const Color(0xFFF01923),
                          ),
                          const SizedBox(height: 14),
                          _StatBar(
                            label: 'XP (${player.xp}/$xpTarget)',
                            value: player.xp / xpTarget,
                            color: const Color(0xFF4630ED),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 40,
                      child: OutlinedButton.icon(
                        onPressed: rpg.isLoading
                            ? null
                            : () => _go(AppRoutes.quests),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _panel,
                          foregroundColor: const Color(0xFFEFE5F4),
                          side: const BorderSide(color: Color(0xFF653166)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 21),
                        label: const Text(
                          'Añadir Avance',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 23),
                    const Row(
                      children: [
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Sugerencias de IA',
                            style: TextStyle(
                              fontFamily: _display,
                              fontSize: 29,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(right: 3),
                          child: Icon(
                            Icons.bolt_outlined,
                            color: Color(0xFFE7DB00),
                            size: 29,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Semantics(
                        button: true,
                        label: 'Consultar sugerencias de IA',
                        child: Material(
                          color: const Color(0xFF19191C),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () => _go(AppRoutes.progress),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 128,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFAA55D3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 4,
                                    margin: const EdgeInsets.fromLTRB(
                                      7,
                                      9,
                                      8,
                                      9,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0xFF13B8F8),
                                          Color(0xFFA453F3),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        0,
                                        8,
                                        14,
                                        8,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            exercise == null
                                                ? 'Tu próxima mejora empieza aquí'
                                                : 'Mejora tu avance en $exercise',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF17AEFF),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            exercise == null
                                                ? 'Registra tus entrenamientos y descubre sugerencias para seguir avanzando.'
                                                : 'Detectamos estancamiento. Consulta una variación personalizada para tu entrenamiento.',
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFFA5A3AA),
                                              fontSize: 16,
                                              height: 1.25,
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
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: TextButton.icon(
                          onPressed: () => _showPlan(credits: true),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 27),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 0,
                            ),
                            backgroundColor: const Color(0xFF8E4EFF),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          icon: const Icon(
                            Icons.bolt_outlined,
                            color: Color(0xFF100528),
                            size: 22,
                          ),
                          label: const Text(
                            'Más Créditos',
                            style: TextStyle(fontSize: 16, height: 1),
                          ),
                        ),
                      ),
                    ),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: Color(0xFFAB4CEA),
                        ),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFF1BF82),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 30),
                    Padding(
                      padding: const EdgeInsets.only(left: 32, right: 19),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDEB),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.warning_rounded,
                              color: Color(0xFFFFC900),
                              size: 17,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Lleva tu entrenamiento al siguiente nivel con más sugerencias de IA.',
                                    style: TextStyle(
                                      color: Color(0xFFD58B00),
                                      fontSize: 12,
                                      height: 1.6,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _showPlan(credits: false),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        'Upgrade To Premium',
                                        style: TextStyle(
                                          fontFamily: _display,
                                          color: Color(0xFFCB8400),
                                          fontSize: 14,
                                          fontStyle: FontStyle.italic,
                                          decoration: TextDecoration.underline,
                                          decorationColor: Color(0xFFCB8400),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (rpg.lastMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          rpg.lastMessage!,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatBar extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _StatBar({
    required this.label,
    required this.value,
    required this.color,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontFamily: _display,
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
      ),
      const SizedBox(height: 5),
      Semantics(
        label: label,
        value: '${(value.clamp(0, 1) * 100).round()}%',
        child: LinearProgressIndicator(
          value: value.clamp(0, 1),
          minHeight: 7,
          color: color,
          backgroundColor: const Color(0xFFD5D1D5),
        ),
      ),
    ],
  );
}
