import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/navigation/app_routes.dart';
import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/widgets/lift_theme.dart';
import '../../../achievements/data/achievements_repository.dart';
import '../../../achievements/presentation/achievements_screen.dart';
import '../../../athlete_profile/presentation/sports_profile_provider.dart';
import '../../../athlete_profile/domain/sports_profile.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/presentation/notifications_provider.dart';
import '../../domain/player_stats.dart';
import '../providers/rpg_provider.dart';
import '../providers/sports_dashboard_provider.dart';

class AthleteScreen extends StatefulWidget {
  const AthleteScreen({
    super.key,
    this.achievementsRepository,
    this.dashboard,
    this.notifications,
    this.now,
  });
  final AchievementsRepository? achievementsRepository;
  final SportsDashboardProvider? dashboard;
  final NotificationsProvider? notifications;
  final DateTime Function()? now;
  @override
  State<AthleteScreen> createState() => _AthleteScreenState();
}

class _AthleteScreenState extends State<AthleteScreen> {
  SportsDashboardProvider? _dashboard;
  NotificationsProvider? _notifications;
  SportsProfileProvider? _profiles;
  bool _ownsDashboard = false, _ownsNotifications = false, _signingOut = false;
  String? _owner;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    if (_dashboard == null) {
      _dashboard = widget.dashboard ?? context.read<SportsDashboardProvider?>();
      if (_dashboard == null) {
        _ownsDashboard = true;
        _dashboard = SportsDashboardProvider(auth);
      }
      _notifications =
          widget.notifications ?? context.read<NotificationsProvider?>();
      if (_notifications == null) {
        _ownsNotifications = true;
        _notifications = NotificationsProvider(auth);
      }
      _profiles = context.read<SportsProfileProvider?>();
    }
    if (_owner == auth.currentUser?.id) return;
    _owner = auth.currentUser?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh() async {
    await Future.wait([
      _dashboard!.refresh(),
      _notifications!.loadCount(),
      if (_profiles != null) _profiles!.load(),
    ]);
  }

  @override
  void dispose() {
    if (_ownsDashboard) _dashboard!.dispose();
    if (_ownsNotifications) _notifications!.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return AnimatedBuilder(
      animation: Listenable.merge([_dashboard!, _notifications!, ?_profiles]),
      builder: (context, _) {
        final player = _dashboard!.player.value;
        return Theme(
          data: LiftTheme.data,
          child: Scaffold(
            appBar: AppBar(title: const Text('Atleta')),
            bottomNavigationBar: const CustomNavBar(currentIndex: 3),
            body: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LiftPanel(
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const CircleAvatar(
                                child: Icon(Icons.person_outline),
                              ),
                              title: Text(
                                auth.currentUser?.username ?? 'Atleta',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: player == null
                                  ? null
                                  : Text(
                                      '${player.rank} · Nivel ${player.level}',
                                    ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _recovery(player),
                          if (player != null) ...[
                            const SizedBox(height: 14),
                            LiftPanel(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Experiencia: ${player.xp} / ${player.level * 1000} XP',
                                  ),
                                  Text(
                                    'Récords personales: ${player.totalPersonalRecords}',
                                  ),
                                  Text(
                                    'Racha: ${player.streakDays} días · Mejor: ${player.bestStreakDays}',
                                  ),
                                  Text(
                                    'Racha semanal: ${player.streakWeeks} semanas · Mejor: ${player.bestStreakWeeks}',
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          _profile(),
                          const SizedBox(height: 14),
                          LiftPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_notifications!.count.loading)
                                  const LinearProgressIndicator(
                                    semanticsLabel:
                                        'Consultando avisos no leídos',
                                  ),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.inbox_outlined),
                                  title: const Text('Bandeja de avisos'),
                                  subtitle: Text(
                                    _notifications!.count.value == null
                                        ? 'Conteo sin consultar'
                                        : '${_notifications!.count.value} avisos sin leer',
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () async {
                                    await Navigator.pushNamed(
                                      context,
                                      AppRoutes.notifications,
                                    );
                                    if (mounted) _notifications!.loadCount();
                                  },
                                ),
                                if (_notifications!.count.error != null)
                                  LiftNotice(
                                    icon: Icons.cloud_off_outlined,
                                    message: 'No se pudo actualizar el conteo de avisos.',
                                    onRetry: _notifications!.loadCount,
                                  ),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.notifications_active_outlined,
                                  ),
                                  title: const Text('Preferencias de avisos'),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.notificationPreferences,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          AchievementOverview(
                            repository: widget.achievementsRepository,
                          ),
                          const SizedBox(height: 14),
                          LiftPanel(
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.history),
                              title: const Text('Historial de entrenamientos'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.pushNamed(
                                context,
                                AppRoutes.history,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          LiftPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Cuenta',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  'Nombre de usuario: ${auth.currentUser?.username ?? 'Sin sesión'}',
                                ),
                                TextButton.icon(
                                  icon: const Icon(Icons.logout),
                                  label: Text(
                                    _signingOut
                                        ? 'Cerrando sesión…'
                                        : 'Cerrar sesión',
                                  ),
                                  onPressed: _signingOut
                                      ? null
                                      : () async {
                                          setState(() => _signingOut = true);
                                          try {
                                            await auth.logout();
                                          } catch (_) {
                                            /* Local session is cleared by AuthProvider. */
                                          }
                                          if (!context.mounted) return;
                                          context.read<RpgProvider?>()?.clear();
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
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _profile() {
    final profile = _profiles?.profile;
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_profiles?.loading == true)
            const LinearProgressIndicator(
              semanticsLabel: 'Cargando perfil deportivo',
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tune),
            title: const Text('Mi perfil deportivo'),
            subtitle: const Text('Objetivo, experiencia y preferencias'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.pushNamed(context, AppRoutes.sportsProfile);
              if (mounted) _profiles?.load();
            },
          ),
          if (_profiles?.error != null)
            LiftNotice(
              icon: Icons.cloud_off_outlined,
              message: 'No se pudo actualizar el perfil deportivo.',
              onRetry: _profiles!.load,
            ),
          if (profile != null) ...[
            Text('Objetivo: ${profileGoals[profile.goal] ?? 'Sin definir'}'),
            Text(
              'Experiencia: ${profileExperience[profile.experience] ?? 'Sin definir'}',
            ),
            Text(
              'Disponibilidad: ${profile.availableDays.length} días · ${profile.minutesPerSession?.toString() ?? '—'} min por sesión',
            ),
            Text(
              'Equipamiento: ${profile.equipment.isEmpty ? 'Sin definir' : profile.equipment.map((e) => profileEquipment[e] ?? e).join(', ')}',
            ),
          ],
        ],
      ),
    );
  }

  Widget _recovery(PlayerStats? player) {
    final state = _dashboard!, now = widget.now?.call() ?? DateTime.now();
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Salud y recuperación diaria',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (state.player.loading)
            const LinearProgressIndicator(
              semanticsLabel: 'Cargando recuperación',
            ),
          if (state.player.problem != null)
            LiftNotice(
              icon: Icons.cloud_off_outlined,
              message: player == null
                  ? 'No se pudo consultar la salud del atleta.'
                  : 'No se pudo actualizar la salud. Se muestran los últimos datos.',
              onRetry: state.loadPlayer,
            ),
          if (player != null) ...[
            const SizedBox(height: 10),
            Text('${player.hp} / 100 HP'),
            LinearProgressIndicator(
              value: (player.hp / 100).clamp(0, 1).toDouble(),
              color: LiftTheme.health,
            ),
            const SizedBox(height: 10),
            if (!player.recoveryStateKnown)
              const Text(
                'Actualiza el estado para consultar la recuperación diaria.',
              )
            else if (player.recoveredToday(now))
              const Text('Ya registraste tu recuperación de hoy.')
            else if (player.hp >= 100)
              const Text('Tu salud está al máximo.')
            else if (player.canRecover(now))
              const Text('Recuperación disponible hoy: hasta +25 HP.')
            else
              const Text(
                'La recuperación no está disponible. Actualiza el estado.',
              ),
            if (player.lastRecoveryDate != null)
              Text(
                'Última recuperación: ${LiftTheme.dateLabel(player.lastRecoveryDate)}',
              ),
            const Text(
              'El día se calcula en America/Guayaquil (UTC−5).',
              style: TextStyle(color: LiftTheme.muted, fontSize: 12),
            ),
            OutlinedButton.icon(
              onPressed:
                  state.recovering ||
                      state.player.loading ||
                      !player.canRecover(now)
                  ? null
                  : () => state.recover(now: now),
              icon: const Icon(Icons.favorite_outline),
              label: Text(
                state.recovering
                    ? 'Registrando…'
                    : 'Registrar recuperación (hasta +25 HP)',
              ),
            ),
          ],
          if (state.recoveryMessage != null)
            Text(
              state.recoveryMessage!,
              style: const TextStyle(color: LiftTheme.accent),
            ),
          if (state.recoveryError != null)
            Text(
              state.recoveryError!,
              style: const TextStyle(color: LiftTheme.health),
            ),
        ],
      ),
    );
  }
}
