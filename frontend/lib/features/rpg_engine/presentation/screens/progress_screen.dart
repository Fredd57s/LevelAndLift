import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/custom_nav_bar.dart';
import '../../data/progression_repository.dart';
import '../providers/progression_provider.dart';
import '../providers/rpg_provider.dart';

class ProgressScreen extends StatefulWidget {
  final String? initialQuestId;
  final ProgressionRepository? repository;
  const ProgressScreen({super.key, this.initialQuestId, this.repository});
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  late final _state = ProgressionProvider(
    widget.repository ?? ProgressionRepository(),
  );
  late String? _questId = widget.initialQuestId;
  @override
  void initState() {
    super.initState();
    _state.load();
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  String _date(DateTime d) => d.toIso8601String().substring(0, 10);
  Future<void> _showSuggestion(Map<String, dynamic> suggestion) =>
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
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
      );
  Future<void> _recommend({String? exercise}) async {
    final result = await _state.recommend(
      questId: exercise == null ? _questId : null,
      exercise: exercise,
    );
    if (mounted && result != null) await _showSuggestion(result);
  }

  Future<void> _refreshProfile() async {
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
      builder: (ctx) => StatefulBuilder(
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
    );
    if (confirmed == true) {
      final changed = await _state.changePlan(
        end: end == null ? null : _date(end!),
        reason: reason,
      );
      if (changed && mounted) await _refreshProfile();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _state,
    builder: (context, _) {
      final data = _state.data;
      final streak = data['compliance'] as Map<String, dynamic>? ?? {};
      final today = data['today'] as String? ?? _date(DateTime.now());
      final pauses = data['pauses'] as List? ?? [];
      final active = pauses.any(
        (p) =>
            '${p['start']}'.compareTo(today) <= 0 &&
            (p['end'] == null || '${p['end']}'.compareTo(today) >= 0),
      );
      final selected = _state.quests.any((q) => q['questId'] == _questId)
          ? _questId
          : null;
      return Scaffold(
        bottomNavigationBar: const CustomNavBar(currentIndex: 2),
        appBar: AppBar(
          title: const Text('Progreso y avisos'),
          actions: [
            IconButton(
              onPressed: _state.loading ? null : _state.load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _state.loading && data.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _state.load,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (_state.loading) const LinearProgressIndicator(),
                    if (_state.error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _state.error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    const Text(
                      'Constancia con tu planificación',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.local_fire_department),
                            title: Text(
                              '${streak['currentDays'] ?? 0} días cumplidos',
                            ),
                            subtitle: Text(
                              'Mejor racha: ${streak['bestDays'] ?? 0} días',
                            ),
                          ),
                          ListTile(
                            leading: const Icon(Icons.event_available),
                            title: Text(
                              '${streak['currentWeeks'] ?? 0} semanas cumplidas',
                            ),
                            subtitle: Text(
                              'Mejor racha: ${streak['bestWeeks'] ?? 0} semanas',
                            ),
                          ),
                          ListTile(
                            title: const Text('Esta semana'),
                            subtitle: Text(
                              '${streak['completedDaysThisWeek'] ?? 0} / ${streak['plannedDaysThisWeek'] ?? 0} días cumplidos\n${streak['pausedSessionsThisWeek'] ?? 0} sesiones pausadas · ${streak['rescheduledSessionsThisWeek'] ?? 0} reprogramadas',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Text(
                      'Un día cuenta al completar todas sus rutinas. Descansos y pausas conservan la racha sin sumar. Una misión requiere al menos el 80 % de sus ejercicios.',
                    ),
                    if (active)
                      const ListTile(
                        leading: Icon(Icons.pause_circle),
                        title: Text('Tu planificación está pausada'),
                        subtitle: Text(
                          'Al reanudar, revisa las sesiones pendientes desde hoy.',
                        ),
                      ),
                    FilledButton.icon(
                      onPressed: _state.changingPlan
                          ? null
                          : () async {
                              if (active) {
                                final changed = await _state.changePlan(
                                  resume: true,
                                );
                                if (changed && mounted) await _refreshProfile();
                              } else {
                                await _pause();
                              }
                            },
                      icon: Icon(active ? Icons.play_arrow : Icons.pause),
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
                        title: const Text('Historial de pausas'),
                        children: [
                          for (final p in pauses)
                            ListTile(
                              title: Text(
                                '${p['start']} — ${p['end'] ?? 'sin fecha de fin'}',
                              ),
                              subtitle: const Text('Pausa registrada'),
                            ),
                        ],
                      ),
                    const Divider(height: 32),
                    const Text(
                      'Sugerencias con IA',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Consulta una mejora para una rutina o para tu progreso general. Las propuestas se guardan y no cambian tu planificación.',
                    ),
                    DropdownButtonFormField<String>(
                      key: ValueKey('${selected}_${_state.quests.length}'),
                      initialValue: selected,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Rutina de referencia',
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('Mi progreso general'),
                        ),
                        ..._state.quests.map(
                          (q) => DropdownMenuItem(
                            value: q['questId'] as String,
                            child: Text(
                              '${q['scheduledDate']} · ${q['title']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: _state.suggesting
                          ? null
                          : (v) => setState(() => _questId = v),
                    ),
                    if (data['aiAvailable'] == false)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Las nuevas sugerencias no están disponibles en este momento. Puedes consultar las guardadas.',
                        ),
                      ),
                    FilledButton.icon(
                      onPressed:
                          _state.suggesting || data['aiAvailable'] == false
                          ? null
                          : () => _recommend(),
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(
                        _state.suggesting
                            ? 'Preparando sugerencia…'
                            : 'Solicitar sugerencia',
                      ),
                    ),
                    if (_state.suggesting) const LinearProgressIndicator(),
                    for (final s in _state.suggestions)
                      Card(
                        child: ListTile(
                          title: Text('${s['title']}'),
                          subtitle: Text('${s['createdAt']}'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _showSuggestion(s),
                        ),
                      ),
                    ExpansionTile(
                      title: const Text('Estancamiento detectado'),
                      subtitle: const Text(
                        'Se comparan tres semanas completas de volumen.',
                      ),
                      children: [
                        if ((data['stagnatedExercises'] as List? ?? []).isEmpty)
                          const ListTile(
                            title: Text('No hay estancamiento detectado'),
                          ),
                        for (final e
                            in data['stagnatedExercises'] as List? ?? [])
                          ListTile(
                            title: Text('$e'),
                            trailing: const Icon(Icons.lightbulb_outline),
                            onTap:
                                _state.suggesting ||
                                    data['aiAvailable'] == false
                                ? null
                                : () => _recommend(exercise: e as String),
                          ),
                      ],
                    ),
                    const Divider(),
                    const Text(
                      'Avisos',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_state.inbox.problem != null ||
                        _state.inboxActionError != null)
                      ListTile(
                        title: const Text(
                          'Avisos temporalmente no disponibles',
                        ),
                        trailing: TextButton(
                          onPressed: _state.loadMessages,
                          child: const Text('Reintentar'),
                        ),
                      )
                    else if (!_state.inbox.loading && _state.messages.isEmpty)
                      const ListTile(title: Text('No tienes avisos')),
                    for (final m in _state.messages)
                      ListTile(
                        leading: Icon(
                          m['read'] == true
                              ? Icons.drafts_outlined
                              : Icons.mail_outline,
                        ),
                        title: Text('${m['message']}'),
                        subtitle: Text('${m['createdAt']}'),
                        onTap: m['read'] == true ? null : () => _state.read(m),
                      ),
                  ],
                ),
              ),
      );
    },
  );
}
