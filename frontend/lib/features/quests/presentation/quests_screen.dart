import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../../../core/navigation/app_routes.dart';
import '../../../core/network/training_api.dart';
import '../../rpg_engine/presentation/providers/rpg_provider.dart';
import '../../rpg_engine/presentation/providers/sports_dashboard_provider.dart';
import '../../rpg_engine/presentation/screens/progress_screen.dart';
import '../data/training_repository.dart';
import '../domain/training_calendar.dart';
import 'quest_provider.dart';
import 'exercise_execution_dialog.dart';
import 'create_quest_screen.dart';

class QuestsScreen extends StatefulWidget {
  final bool history;
  final TrainingRepository? repository;
  const QuestsScreen({super.key, this.history = false, this.repository});
  @override
  State<QuestsScreen> createState() => _QuestsScreenState();
}

class _QuestsScreenState extends State<QuestsScreen> {
  late final _state = QuestProvider(widget.repository ?? TrainingRepository());
  late DateTime _week = DateUtils.addDaysToDate(
    trainingToday(),
    1 - trainingToday().weekday,
  );
  bool _allDates = true;
  bool _copying = false;
  bool _canceling = false;
  String? _copyPayload;
  String? _copyRequestKey;
  final _savingTemplates = <String>{};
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

  String _date(DateTime date) => trainingDateKey(date);
  void _message(String text, {bool checkSaved = false}) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          action: checkSaved
              ? SnackBarAction(
                  label: 'Consultar estado',
                  onPressed: _state.load,
                )
              : null,
        ),
      );
    }
  }

  Future<void> _refreshPlayer() async {
    await context.read<SportsDashboardProvider?>()?.refresh(
      afterMutation: true,
    );
    if (!mounted) return;
    final rpg = context.read<RpgProvider>();
    if (rpg.player.id.isNotEmpty) await rpg.loadPlayer(rpg.player.id);
  }

  Future<void> _record(
    Map<String, dynamic> quest,
    Map<String, dynamic> exercise,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExerciseExecutionDialog(
        exercise: exercise,
        save: (values) => _state.record(quest, exercise, values),
        readSaved: () => _state.savedExercise(
          quest['questId'] as String,
          exercise['id'] as String,
        ),
      ),
    );
    if (saved == true) _message('Ejercicio guardado');
  }

  Future<void> _edit(Map<String, dynamic> quest) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateQuestScreen(
          initialQuest: quest,
          repository: _state.repository,
        ),
      ),
    );
    if (mounted) {
      await _state.load();
      if (changed == true && mounted) await _refreshPlayer();
    }
  }

  Future<void> _saveTemplate(Map<String, dynamic> quest) async {
    final id = quest['questId'] as String;
    setState(() => _savingTemplates.add(id));
    try {
      await _state.repository.createTemplate({'sourceQuestId': id});
      _message('Plantilla guardada');
    } catch (error) {
      _message('$error');
    } finally {
      if (mounted) setState(() => _savingTemplates.remove(id));
    }
  }

  Future<void> _cancel(Map<String, dynamic> quest) async {
    final scope = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar sesión'),
        content: const Text(
          'Las sesiones canceladas no suman XP ni cuentan como incumplidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Solo esta'),
          ),
          if (quest['planId'] != null)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Esta y futuras de la serie'),
            ),
        ],
      ),
    );
    if (scope == null || !mounted) return;
    setState(() => _canceling = true);
    try {
      await _state.repository.change({
        'questId': quest['questId'],
        'futureSeries': scope,
        'cancel': true,
      });
      await _state.load();
      if (mounted) await _refreshPlayer();
    } catch (e) {
      _message('$e', checkSaved: true);
    } finally {
      if (mounted) setState(() => _canceling = false);
    }
  }

  Future<void> _copyWeek() async {
    final today = trainingToday();
    final first = DateUtils.addDaysToDate(today, -365);
    final last = lastTrainingDate(today);
    var source = clampTrainingDate(_week, first, last);
    var weeks = 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Repetir una semana'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Semana de origen'),
                subtitle: Text(_date(source)),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final day = await showDatePicker(
                    context: ctx,
                    initialDate: clampTrainingDate(source, first, last),
                    firstDate: first,
                    lastDate: last,
                  );
                  if (day != null && ctx.mounted) {
                    update(
                      () => source = DateUtils.addDaysToDate(
                        day,
                        1 - day.weekday,
                      ),
                    );
                  }
                },
              ),
              DropdownButtonFormField<int>(
                initialValue: weeks,
                decoration: const InputDecoration(
                  labelText: 'Semanas siguientes',
                ),
                items: [1, 2, 3, 4, 8, 12]
                    .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                    .toList(),
                onChanged: (n) => update(() => weeks = n ?? 1),
              ),
              const Text(
                'Copia las rutinas a las semanas inmediatamente siguientes. Las fechas destino deben ser de hoy en adelante.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Repetir'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _copying = true);
    final payload = '${_date(source)}/$weeks';
    if (_copyPayload != payload) {
      _copyPayload = payload;
      _copyRequestKey = newRequestKey();
    }
    try {
      await _state.repository.copyWeek(_date(source), weeks, _copyRequestKey!);
      _copyPayload = null;
      _copyRequestKey = null;
      await _state.load();
      _message('Semana repetida sin duplicar sesiones existentes');
    } catch (e) {
      _message('$e', checkSaved: true);
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _state,
    builder: (context, _) {
      final busy =
          _state.loading || _state.saving.isNotEmpty || _copying || _canceling;
      final today = _date(trainingToday());
      final quests =
          _state.quests
              .where((q) => (q['status'] == 'COMPLETED') == widget.history)
              .where(
                (q) =>
                    _allDates ||
                    (q['scheduledDate'] != null &&
                        q['scheduledDate'].compareTo(_date(_week)) >= 0 &&
                        q['scheduledDate'].compareTo(
                              _date(_week.add(const Duration(days: 7))),
                            ) <
                            0),
              )
              .toList()
            ..sort(
              (a, b) =>
                  '${a['scheduledDate']}'.compareTo('${b['scheduledDate']}'),
            );
      return Theme(
        data: LiftTheme.data,
        child: Scaffold(
          bottomNavigationBar: CustomNavBar(
            currentIndex: widget.history ? 3 : 1,
            isTopLevel: !widget.history,
          ),
          appBar: AppBar(
            title: Text(widget.history ? 'Historial' : 'Misiones'),
            actions: [
              if (!widget.history)
                IconButton(
                  tooltip: 'Repetir semana',
                  onPressed: busy ? null : _copyWeek,
                  icon: const Icon(Icons.event_repeat),
                ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: busy ? null : _state.load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          floatingActionButton: widget.history
              ? null
              : FloatingActionButton.extended(
                  onPressed: () async {
                    await Navigator.pushNamed<bool>(
                      context,
                      AppRoutes.createQuest,
                    );
                    if (mounted) await _state.load();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Crear planificación'),
                ),
          body: _state.loading && _state.quests.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _state.load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (_state.loading || _copying || _canceling)
                        const LinearProgressIndicator(),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Por semana'),
                            icon: Icon(Icons.date_range_outlined),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Todas las fechas'),
                          ),
                        ],
                        selected: {_allDates},
                        onSelectionChanged: (selection) =>
                            setState(() => _allDates = selection.single),
                      ),
                      const SizedBox(height: 14),
                      if (!_allDates)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: () => setState(
                                () => _week = _week.subtract(
                                  const Duration(days: 7),
                                ),
                              ),
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Flexible(
                              child: Text(
                                '${LiftTheme.date(_week)} – ${LiftTheme.date(_week.add(const Duration(days: 6)))}',
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(
                                () =>
                                    _week = _week.add(const Duration(days: 7)),
                              ),
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      if (_state.error != null)
                        LiftNotice(
                          icon: Icons.cloud_off_outlined,
                          message: _state.error!,
                          onRetry: _state.load,
                        )
                      else if (quests.isEmpty)
                        const LiftNotice(
                          icon: Icons.event_note_outlined,
                          message: 'No hay sesiones para estas fechas.',
                        ),
                      for (final q in quests)
                        Builder(
                          builder: (context) {
                            final done = q['status'] == 'COMPLETED';
                            final excused =
                                q['status'] == 'PAUSED' ||
                                q['status'] == 'CANCELLED';
                            final date = q['scheduledDate'] as String?;
                            final future =
                                date != null && date.compareTo(today) > 0;
                            final canExecute = !done && !excused && !future;
                            final editable =
                                !done &&
                                !excused &&
                                date != null &&
                                date.compareTo(today) >= 0;
                            final exercises = (q['exercises'] as List? ?? [])
                                .whereType<Map<String, dynamic>>();
                            final reached = exercises
                                .where(exerciseGoalReached)
                                .length;
                            final required = requiredExercises(
                              exercises.length,
                            );
                            final canClose =
                                exercises.isNotEmpty && reached >= required;
                            final tone = done
                                ? LiftTheme.accent
                                : excused
                                ? LiftTheme.muted
                                : LiftTheme.amber;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: LiftPanel(
                                padding: EdgeInsets.zero,
                                child: ExpansionTile(
                                  key: PageStorageKey(q['questId']),
                                  title: Text(
                                    '${q['title']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Wrap(
                                    spacing: 10,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        LiftTheme.dateLabel(q['scheduledDate']),
                                      ),
                                      Text(
                                        missionStatusLabel(q['status']),
                                        style: TextStyle(
                                          color: tone,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (exercises.isNotEmpty)
                                        Text(
                                          '$reached/${exercises.length} cumplidos',
                                        ),
                                    ],
                                  ),
                                  children: [
                                    if (q['originalScheduledDate'] != null &&
                                        q['originalScheduledDate'] !=
                                            q['scheduledDate'])
                                      Text(
                                        'Reprogramada desde ${LiftTheme.dateLabel(q['originalScheduledDate'])}',
                                      ),
                                    for (final e in exercises)
                                      Builder(
                                        builder: (context) {
                                          final completed = exerciseGoalReached(
                                            e,
                                          );
                                          return ListTile(
                                            title: Text('${e['name']}'),
                                            subtitle: Text(
                                              'Objetivo: ${e['targetSets']} × ${e['targetReps']} · ${e['targetWeightKg']} kg\nRealizado: ${e['completedSets']} × ${e['completedReps']} · ${e['completedWeightKg']} kg',
                                            ),
                                            leading: Icon(
                                              completed
                                                  ? Icons.check_circle
                                                  : Icons.fitness_center,
                                            ),
                                            trailing:
                                                _state.saving.contains(e['id'])
                                                ? const SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child:
                                                        CircularProgressIndicator(),
                                                  )
                                                : canExecute
                                                ? const Icon(Icons.edit)
                                                : null,
                                            enabled: canExecute && !busy,
                                            onTap: canExecute && !busy
                                                ? () => _record(q, e)
                                                : null,
                                          );
                                        },
                                      ),
                                    if (future && !done && !excused)
                                      const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: Text(
                                          'Podrás registrar ejercicios desde la fecha programada.',
                                        ),
                                      ),
                                    if (canExecute && !canClose && required > 0)
                                      Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Text(
                                          'Cumple al menos $required de ${exercises.length} ejercicios para cerrar la misión.',
                                        ),
                                      ),
                                    if (canExecute)
                                      Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: FilledButton(
                                          onPressed: busy || !canClose
                                              ? null
                                              : () async {
                                                  try {
                                                    await _state.complete(q);
                                                    _message(
                                                      'Misión completada',
                                                    );
                                                    if (mounted) {
                                                      await _refreshPlayer();
                                                    }
                                                  } catch (e) {
                                                    _message(
                                                      '$e',
                                                      checkSaved: true,
                                                    );
                                                  }
                                                },
                                          child: Text(
                                            _state.saving.contains(q['questId'])
                                                ? 'Completando…'
                                                : 'Completar misión',
                                          ),
                                        ),
                                      ),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      children: [
                                        if (editable)
                                          TextButton.icon(
                                            onPressed: busy
                                                ? null
                                                : () => _edit(q),
                                            icon: const Icon(
                                              Icons.edit_calendar,
                                            ),
                                            label: const Text(
                                              'Editar / reprogramar',
                                            ),
                                          ),
                                        if (editable)
                                          TextButton.icon(
                                            onPressed: busy
                                                ? null
                                                : () => _cancel(q),
                                            icon: const Icon(Icons.event_busy),
                                            label: const Text('Cancelar'),
                                          ),
                                        if (exercises.isNotEmpty)
                                          TextButton.icon(
                                            onPressed:
                                                _savingTemplates.contains(
                                                  q['questId'],
                                                )
                                                ? null
                                                : () => _saveTemplate(q),
                                            icon: const Icon(
                                              Icons.bookmark_add_outlined,
                                            ),
                                            label: const Text(
                                              'Guardar como plantilla',
                                            ),
                                          ),
                                        TextButton.icon(
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => ProgressScreen(
                                                initialQuestId:
                                                    q['questId'] as String,
                                              ),
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.lightbulb_outline,
                                          ),
                                          label: const Text('Sugerencia IA'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}
