import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/custom_nav_bar.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/widgets/lift_theme.dart';
import '../../data/progression_repository.dart';
import '../providers/progression_provider.dart';
import '../providers/rpg_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/sports_dashboard_provider.dart';
import '../widgets/game_status_panel.dart';

class ProgressScreen extends StatefulWidget {
  final String? initialQuestId;
  final ProgressionRepository? repository;
  final SportsDashboardProvider? dashboard;
  const ProgressScreen({
    super.key,
    this.initialQuestId,
    this.repository,
    this.dashboard,
  });
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  SportsDashboardProvider? _dashboard;
  bool _ownsDashboard = false;
  ProgressionProvider get _state => _dashboard!.progress;
  late String? _questId = widget.initialQuestId;
  bool _showInbox = false;
  final _recommendations = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.initialQuestId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _recommendations.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(
            target,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dashboard != null) return;
    _dashboard = widget.dashboard ?? context.read<SportsDashboardProvider?>();
    if (_dashboard == null) {
      _ownsDashboard = true;
      _dashboard = SportsDashboardProvider(
        context.read<AuthProvider>(),
        progressionRepository: widget.repository,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _dashboard!.refresh();
    });
  }

  @override
  void dispose() {
    if (_ownsDashboard) _dashboard!.dispose();
    super.dispose();
  }

  String _date(DateTime d) => d.toIso8601String().substring(0, 10);
  Future<void> _showSuggestion(Map<String, dynamic> suggestion) =>
      showDialog<void>(
        context: context,
        builder: (ctx) => Theme(
          data: LiftTheme.data,
          child: AlertDialog(
            title: Text('${suggestion['title'] ?? 'Sugerencia'}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText('${suggestion['recommendation']}'),
                  const SizedBox(height: 12),
                  const Text(
                    'Revisa la propuesta antes de aplicarla. Tu rutina no se modifica automáticamente.',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      );
  Future<void> _recommend({String? exercise}) async {
    final result = await _state.recommend(
      questId: exercise == null ? _questId : null,
      exercise: exercise,
    );
    if (mounted && result != null) await _showSuggestion(result);
  }

  Future<void> _refreshProfile() async {
    await _dashboard!.refresh(afterMutation: true);
    if (!mounted) return;
    final rpg = context.read<RpgProvider?>();
    if (rpg != null && rpg.player.id.isNotEmpty) {
      await rpg.loadPlayer(rpg.player.id);
    }
  }

  Future<void> _pause() async {
    DateTime? end;
    var reason = 'PERSONAL';
    final today =
        DateTime.tryParse(_state.data['today'] as String? ?? '') ??
        DateUtils.dateOnly(DateTime.now());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Theme(
        data: LiftTheme.data,
        child: StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: const Text('Pausar planificación'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Desde hoy se conserva tu racha sin sumar días, XP ni penalizaciones por las sesiones pausadas. No cambia faltas anteriores.',
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: reason,
                    decoration: const InputDecoration(
                      labelText: 'Motivo general',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'PERSONAL',
                        child: Text('Personal'),
                      ),
                      DropdownMenuItem(
                        value: 'HEALTH',
                        child: Text('Salud / recuperación'),
                      ),
                      DropdownMenuItem(value: 'AGENDA', child: Text('Agenda')),
                    ],
                    onChanged: (v) => update(() => reason = v ?? 'PERSONAL'),
                  ),
                  ListTile(
                    title: const Text('Último día de pausa'),
                    subtitle: Text(
                      end == null ? 'Hasta que decidas reanudar' : _date(end!),
                    ),
                    trailing: const Icon(Icons.calendar_month),
                    onTap: () async {
                      final selected = await showDatePicker(
                        context: ctx,
                        initialDate: end ?? today,
                        firstDate: today,
                        lastDate: today.add(const Duration(days: 365)),
                      );
                      if (selected != null) update(() => end = selected);
                    },
                  ),
                  if (end != null)
                    TextButton(
                      onPressed: () => update(() => end = null),
                      child: const Text('Sin fecha de fin'),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Pausar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed == true) {
      final changed = await _state.changePlan(
        end: end == null ? null : _date(end!),
        reason: reason,
      );
      if (changed && mounted) await _refreshProfile();
    }
  }

  Future<void> _refresh() =>
      _showInbox ? _state.loadMessages() : _dashboard!.refresh();

  @override
  Widget build(BuildContext context) => Theme(
    data: LiftTheme.data,
    child: AnimatedBuilder(
      animation: _dashboard!,
      builder: (context, _) {
        final loading = _showInbox ? _state.inbox.loading : _state.loading;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Progreso y avisos'),
            actions: [
              IconButton(
                tooltip: 'Actualizar',
                onPressed: loading ? null : _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          bottomNavigationBar: const CustomNavBar(currentIndex: 2),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              key: ValueKey(_showInbox),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Resumen'),
                              icon: Icon(Icons.insights_rounded),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Avisos'),
                              icon: Icon(Icons.notifications_none_rounded),
                            ),
                          ],
                          selected: {_showInbox},
                          onSelectionChanged: (selection) {
                            setState(() => _showInbox = selection.single);
                            if (_showInbox && _state.inbox.value == null) {
                              _state.loadMessages();
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        if (loading) ...[
                          const LinearProgressIndicator(),
                          const SizedBox(height: 12),
                        ],
                        if (!_showInbox) ...[
                          OutlinedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.advancedStatistics,
                            ),
                            icon: const Icon(Icons.query_stats),
                            label: const Text('Estadísticas avanzadas'),
                          ),
                          const SizedBox(height: 14),
                        ],
                        if (_showInbox) ..._inbox() else ..._summary(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  List<Widget> _summary() {
    final streak = _state.data['compliance'] as Map<String, dynamic>?;
    return [
      GameStatusPanel(dashboard: _dashboard!),
      const SizedBox(height: 12),
      if (_state.overview.problem != null) ...[
        LiftNotice(
          icon: Icons.cloud_off_outlined,
          message: streak == null ? 'No pudimos cargar tu progreso.' : 'El progreso no se pudo actualizar. Estos son tus últimos datos.',
          onRetry: _state.loadOverview,
        ),
        const SizedBox(height: 12),
      ],
      if (_state.overview.loading)
        const LinearProgressIndicator(semanticsLabel: 'Cargando progreso'),
      if (!_state.overview.loading &&
          _state.overview.problem == null &&
          streak == null)
        const Text('Aún no hay datos de progreso.'),
      if (streak != null) ...[
        _WeekPanel(streak: streak),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, size) {
            final cards = [
              _StreakCard(
                icon: Icons.local_fire_department_outlined,
                title: 'Racha de días',
                current: streak['currentDays'],
                best: streak['bestDays'],
                singular: 'día',
                plural: 'días',
              ),
              _StreakCard(
                icon: Icons.event_available_outlined,
                title: 'Racha semanal',
                current: streak['currentWeeks'],
                best: streak['bestWeeks'],
                singular: 'semana',
                plural: 'semanas',
              ),
            ];
            final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
            if (size.maxWidth < 304 || largeText) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [cards.first, const SizedBox(height: 10), cards.last],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cards.first),
                const SizedBox(width: 10),
                Expanded(child: cards.last),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        const LiftPanel(
          padding: EdgeInsets.zero,
          child: ExpansionTile(
            leading: Icon(Icons.info_outline_rounded, size: 20),
            title: Text('¿Cómo se calcula mi racha?'),
            childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                'Un día cuenta cuando completas todas sus rutinas. Descansos y pausas conservan la racha sin sumar días. Para cerrar una misión, completa al menos el 80 % de sus ejercicios.',
                style: TextStyle(color: LiftTheme.muted, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (_state.overview.value != null) ...[
        _plan(),
        const SizedBox(height: 12),
      ],
      _suggestions(),
    ];
  }

  Widget _plan() {
    final data = _state.data;
    final today = data['today'] as String? ?? _date(DateTime.now());
    final pauses = (data['pauses'] as List? ?? [])
        .whereType<Map<String, dynamic>>();
    final active = pauses.any(
      (pause) =>
          '${pause['start']}'.compareTo(today) <= 0 &&
          (pause['end'] == null || '${pause['end']}'.compareTo(today) >= 0),
    );
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(
            active ? Icons.pause_circle_outline : Icons.calendar_month_outlined,
            'Planificación',
          ),
          if (active) ...[
            const SizedBox(height: 8),
            const Text(
              'Tu planificación está pausada.',
              style: TextStyle(color: LiftTheme.amber),
            ),
          ],
          if (_state.planningError != null) ...[
            const SizedBox(height: 8),
            Text(
              _state.planningError!,
              style: const TextStyle(color: LiftTheme.health),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _state.changingPlan || _state.overview.loading
                ? null
                : () async {
                    if (active) {
                      final changed = await _state.changePlan(resume: true);
                      if (changed && mounted) await _refreshProfile();
                    } else {
                      await _pause();
                    }
                  },
            icon: Icon(active ? Icons.play_arrow_rounded : Icons.pause_rounded),
            label: Text(
              _state.changingPlan
                  ? 'Actualizando…'
                  : active
                  ? 'Reanudar planificación'
                  : 'Pausar planificación',
            ),
          ),
          if (pauses.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Historial de pausas'),
              children: [
                for (final pause in pauses)
                  ListTile(
                    title: Text(
                      '${LiftTheme.dateLabel(pause['start'])} — '
                      '${pause['end'] == null ? 'sin fecha de fin' : LiftTheme.dateLabel(pause['end'])}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _suggestions() {
    final selected = _state.quests.any((quest) => quest['questId'] == _questId)
        ? _questId
        : null;
    final available = _state.data['aiAvailable'] != false;
    final canSuggest = !_state.suggesting && available;
    final stagnant = (_state.data['stagnatedExercises'] as List? ?? [])
        .whereType<String>();
    return LiftPanel(
      key: _recommendations,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(Icons.auto_awesome_outlined, 'Sugerencias con IA'),
          const SizedBox(height: 12),
          if (_state.routineList.problem != null) ...[
            const Text(
              'No se pudo actualizar la lista de rutinas.',
              style: TextStyle(color: LiftTheme.muted),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _state.loadQuests,
                child: const Text('Reintentar rutinas'),
              ),
            ),
          ],
          DropdownButtonFormField<String>(
            key: ValueKey(selected ?? 'general'),
            initialValue: selected,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Rutina de referencia',
            ),
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Mi progreso general'),
              ),
              for (final quest in _state.quests)
                DropdownMenuItem(
                  value: quest['questId'] as String,
                  child: Text(
                    '${LiftTheme.dateLabel(quest['scheduledDate'])} · ${quest['title']}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _state.suggesting
                ? null
                : (id) => setState(() => _questId = id),
          ),
          const SizedBox(height: 10),
          if (!available)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Las nuevas sugerencias no están disponibles.',
                style: TextStyle(color: LiftTheme.muted),
              ),
            ),
          FilledButton.icon(
            onPressed: canSuggest ? () => _recommend() : null,
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(
              _state.suggesting
                  ? 'Preparando sugerencia…'
                  : 'Solicitar sugerencia',
            ),
          ),
          if (_state.suggesting) const LinearProgressIndicator(),
          if (_state.suggestionError != null) ...[
            const SizedBox(height: 8),
            Text(
              _state.suggestionError!,
              style: const TextStyle(color: LiftTheme.health),
            ),
          ],
          for (final item in _state.suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${item['title']}'),
              subtitle: Text(LiftTheme.dateLabel(item['createdAt'])),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showSuggestion(item),
            ),
          if (_state.overview.value != null)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Estancamiento detectado'),
              subtitle: const Text('Compara tres semanas completas.'),
              children: [
                if (stagnant.isEmpty)
                  const ListTile(title: Text('No hay estancamiento detectado')),
                for (final exercise in stagnant)
                  ListTile(
                    title: Text(exercise),
                    trailing: const Icon(Icons.lightbulb_outline),
                    onTap: canSuggest
                        ? () => _recommend(exercise: exercise)
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _inbox() {
    final problem = _state.inbox.problem ?? _state.inboxActionError;
    final messages = _state.messages;
    return [
      if (problem != null)
        LiftNotice(
          icon: Icons.notifications_off_outlined,
          message: messages.isEmpty ? 'Avisos temporalmente no disponibles.' : 'No se pudieron actualizar los avisos. Se muestran los últimos datos.',
          onRetry: _state.loadMessages,
        )
      else if (_state.inbox.value != null && messages.isEmpty)
        const LiftNotice(
          icon: Icons.inbox_outlined,
          message: 'Aún no tienes avisos.',
        ),
      for (final item in messages)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: LiftPanel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(
                item['read'] == true
                    ? Icons.drafts_outlined
                    : Icons.mark_email_unread_outlined,
              ),
              title: Text(
                '${item['message']}',
                style: TextStyle(
                  fontWeight: item['read'] == true
                      ? FontWeight.w400
                      : FontWeight.w700,
                ),
              ),
              subtitle: Text(LiftTheme.dateLabel(item['createdAt'])),
              onTap: item['read'] == true ? null : () => _state.read(item),
            ),
          ),
        ),
    ];
  }
}

Widget _sectionTitle(IconData icon, String label) => Row(
  children: [
    Icon(icon, size: 21, color: LiftTheme.accent),
    const SizedBox(width: 8),
    Expanded(
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
      ),
    ),
  ],
);

class _WeekPanel extends StatelessWidget {
  const _WeekPanel({required this.streak});
  final Map<String, dynamic> streak;

  @override
  Widget build(BuildContext context) {
    final planned = (streak['plannedDaysThisWeek'] as num?)?.toInt();
    final completed = (streak['completedDaysThisWeek'] as num?)?.toInt();
    return LiftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Esta semana',
            style: TextStyle(
              fontFamily: LiftTheme.display,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            planned == null || completed == null
                ? 'Cumplimiento sin datos'
                : planned == 0
                ? 'Aún no hay días planificados'
                : '$completed de $planned días cumplidos',
            style: const TextStyle(
              color: LiftTheme.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (planned != null && planned > 0 && completed != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: (completed / planned).clamp(0, 1).toDouble(),
              minHeight: 7,
              semanticsLabel: 'Cumplimiento semanal',
              borderRadius: BorderRadius.circular(8),
              color: LiftTheme.violet,
              backgroundColor: LiftTheme.elevated,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 5,
            children: [
              if (streak['pausedSessionsThisWeek'] case final num paused)
                Text(
                  '$paused ${paused == 1 ? 'pausada' : 'pausadas'}',
                  style: const TextStyle(color: LiftTheme.muted),
                ),
              if (streak['rescheduledSessionsThisWeek'] case final num moved)
                Text(
                  '$moved ${moved == 1 ? 'reprogramada' : 'reprogramadas'}',
                  style: const TextStyle(color: LiftTheme.muted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({
    required this.icon,
    required this.title,
    required this.current,
    required this.best,
    required this.singular,
    required this.plural,
  });
  final IconData icon;
  final String title;
  final Object? current;
  final Object? best;
  final String singular;
  final String plural;

  String quantity(Object? value) =>
      value is num ? '$value ${value == 1 ? singular : plural}' : '—';

  @override
  Widget build(BuildContext context) => LiftPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 21, color: LiftTheme.accent),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(color: LiftTheme.muted, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(
          quantity(current),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        Text(
          'Mejor · ${quantity(best)}',
          style: const TextStyle(color: LiftTheme.muted, fontSize: 12),
        ),
      ],
    ),
  );
}
