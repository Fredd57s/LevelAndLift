import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/network/training_api.dart';
import '../../../core/presentation/ai_response_text.dart';
import '../../../core/widgets/custom_nav_bar.dart';
import '../../../core/widgets/lift_theme.dart';
import '../data/training_repository.dart';
import '../domain/training_calendar.dart';
import 'exercise_catalog_screen.dart';
import 'routine_draft_screen.dart';
import 'routine_templates_screen.dart';

class CreateQuestScreen extends StatefulWidget {
  final Map<String, dynamic>? initialQuest;
  final Map<String, dynamic>? initialTemplate;
  final Map<String, dynamic>? initialDraft;
  final TrainingRepository? repository;
  const CreateQuestScreen({
    super.key,
    this.initialQuest,
    this.initialTemplate,
    this.initialDraft,
    this.repository,
  });
  @override
  State<CreateQuestScreen> createState() => _CreateQuestScreenState();
}

class _Target {
  String? catalogId;
  final name = TextEditingController();
  final sets = TextEditingController(text: '3');
  final reps = TextEditingController(text: '10');
  final weight = TextEditingController(text: '0');
  void dispose() {
    name.dispose();
    sets.dispose();
    reps.dispose();
    weight.dispose();
  }
}

class _CreateQuestScreenState extends State<CreateQuestScreen> {
  final _title = TextEditingController();
  final _targets = <_Target>[_Target()];
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  bool _dirty = false;
  late DateTime _date = trainingToday();
  late DateTime _end = DateUtils.addDaysToDate(_date, 27);
  late final Set<int> _weekdays = {_date.weekday};
  final Set<String> _dates = {};
  int _mode = 0;
  int _interval = 1;
  bool _futureSeries = false;
  String _requestKey = newRequestKey();
  String? _lastPayload;
  Map<String, dynamic>? _activeTemplate;
  bool _aiDraft = false;
  bool get _editing => widget.initialQuest != null;
  bool get _templateEditor => widget.initialTemplate != null;
  bool get _canSelectTemplate => !_editing && !_templateEditor;
  bool get _hasExecution =>
      ((widget.initialQuest?['exercises'] as List?) ?? []).any(
        (e) =>
            (e['completedSets'] as num) > 0 ||
            (e['completedReps'] as num) > 0 ||
            (e['completedWeightKg'] as num) > 0,
      );
  late final TrainingRepository _repository =
      widget.repository ?? TrainingRepository();
  String? _error;
  @override
  void initState() {
    super.initState();
    final q = widget.initialQuest;
    if (q != null) {
      _date = DateTime.parse(q['scheduledDate'] as String);
      _loadTargets(q);
    } else if (widget.initialTemplate case final template?) {
      _loadTargets(template);
    } else if (widget.initialDraft case final draft?) {
      _applyDraft(draft, rendered: false);
    }
  }

  void _loadTargets(Map<String, dynamic> source, {bool rendered = false}) {
    final old = _targets.toList();
    _title.text = source['title'] as String;
    _targets.clear();
    for (final exercise in source['exercises'] as List) {
      final target = _Target();
      target.catalogId = exercise['catalogId'] as String?;
      target.name.text = exercise['name'] as String;
      target.sets.text = '${exercise['targetSets'] ?? exercise['sets']}';
      target.reps.text = '${exercise['targetReps'] ?? exercise['reps']}';
      target.weight.text =
          '${exercise['targetWeightKg'] ?? exercise['weightKg']}';
      _targets.add(target);
    }
    void disposeOld() {
      for (final target in old) {
        target.dispose();
      }
    }

    if (rendered) {
      WidgetsBinding.instance.addPostFrameCallback((_) => disposeOld());
    } else {
      disposeOld();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    for (final t in _targets) {
      t.dispose();
    }
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (_saving) return false;
    if (!_dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('¿Salir sin guardar?'),
            content: const Text('Los cambios del formulario se perderán.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Seguir editando'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Salir'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _selectExercise(_Target target) async {
    final exercise = await Navigator.push<ExerciseCatalogItem>(
      context,
      MaterialPageRoute(
        builder: (_) => ExerciseCatalogScreen(repository: _repository),
      ),
    );
    if (!mounted || exercise == null) return;
    setState(() {
      target.catalogId = exercise.id;
      target.name.text = exercise.name;
      _dirty = true;
    });
  }

  Future<void> _selectTemplate() async {
    final template = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => RoutineTemplatesScreen(
          repository: _repository,
          edit: (context, template) => Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => CreateQuestScreen(
                repository: _repository,
                initialTemplate: template,
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || template == null) return;
    setState(() {
      _loadTargets(template, rendered: true);
      _activeTemplate = template;
      _aiDraft = false;
      _dirty = true;
    });
  }

  Future<void> _generateDraft() async {
    final draft = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => RoutineDraftScreen(repository: _repository),
      ),
    );
    if (!mounted || draft == null) return;
    setState(() => _applyDraft(draft, rendered: true));
  }

  void _applyDraft(Map<String, dynamic> draft, {required bool rendered}) {
    final days = (draft['weekdays'] as List).cast<int>();
    final today = trainingToday();
    final suggestedDates =
        days
            .map(
              (day) =>
                  DateUtils.addDaysToDate(today, (day - today.weekday + 7) % 7),
            )
            .toList()
          ..sort();
    _loadTargets(draft, rendered: rendered);
    final title = aiResponseText(_title.text).replaceAll(RegExp(r'\s+'), ' ');
    _title.text = title.isEmpty ? 'Rutina sugerida' : title;
    _activeTemplate = null;
    _aiDraft = true;
    _mode = 1;
    _date = suggestedDates.first;
    _end = DateUtils.addDaysToDate(_date, 27);
    _dates
      ..clear()
      ..addAll(
        suggestedDates.map((date) => date.toIso8601String().substring(0, 10)),
      );
    _weekdays
      ..clear()
      ..addAll(days);
    _dirty = true;
  }

  Future<void> _requestBack() async {
    if (!await _confirmLeave() || !mounted) return;
    setState(() => _dirty = false);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.pop(context);
  }

  bool _targetsChanged(List<Map<String, dynamic>> targets) {
    final original = widget.initialQuest!['exercises'] as List;
    if (original.length != targets.length) return true;
    for (var index = 0; index < targets.length; index++) {
      final before = original[index] as Map<String, dynamic>;
      final after = targets[index];
      if (before['name'] != after['name'] ||
          before['catalogId'] != after['catalogId'] ||
          before['targetSets'] != after['sets'] ||
          before['targetReps'] != after['reps'] ||
          before['targetWeightKg'] != after['weightKg']) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _confirmEdit() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmar cambios'),
          content: Text(
            _futureSeries
                ? 'Se actualizarán esta sesión y las futuras de la serie.'
                : 'Se actualizará la sesión del ${LiftTheme.date(_date)}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _checkSavedPlan() async {
    late final untilReload = _repository.list();
    final initial = widget.initialQuest;
    final title = _title.text.trim();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Planificación guardada'),
        content: SizedBox(
          width: 360,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: untilReload,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return Text('No se pudo consultar. ${snapshot.error}');
              }
              final rows = snapshot.data!.where(
                (row) => initial == null
                    ? row['title'] == title
                    : row['questId'] == initial['questId'] ||
                          (initial['planId'] != null &&
                              row['planId'] == initial['planId']),
              );
              if (rows.isEmpty) {
                return const Text(
                  'No hay sesiones guardadas para esta consulta.',
                );
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final row in rows)
                      ListTile(
                        title: Text(row['title'] as String),
                        subtitle: Text(
                          '${LiftTheme.dateLabel(row['scheduledDate'])} · ${missionStatusLabel(row['status'])}',
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _save({bool asTemplate = false}) async {
    if (_saving || !_form.currentState!.validate()) return;
    if (_editing && !await _confirmEdit()) return;
    if (!mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final body = <String, dynamic>{
        'title': _title.text.trim(),
        'exercises': _targets
            .map(
              (t) => {
                'name': t.name.text.trim(),
                'catalogId': ?t.catalogId,
                'sets': int.parse(t.sets.text),
                'reps': int.parse(t.reps.text),
                'weightKg': double.parse(t.weight.text.replaceAll(',', '.')),
              },
            )
            .toList(),
      };
      final date = trainingDateKey(_date);
      if (_templateEditor) {
        body['version'] = widget.initialTemplate!['version'];
        await _repository.editTemplate(
          widget.initialTemplate!['id'] as String,
          body,
        );
      } else if (asTemplate) {
        await _repository.createTemplate(body);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Plantilla guardada')));
        }
        return;
      } else if (_editing) {
        body.addAll({
          'questId': widget.initialQuest!['questId'],
          'date': date,
          'futureSeries': _futureSeries,
          'cancel': false,
        });
        if (_hasExecution ||
            !_targetsChanged(body['exercises'] as List<Map<String, dynamic>>)) {
          body.remove('exercises');
        }
        await _repository.change(body);
      } else {
        if (_mode == 2) {
          if (recurringSessionCount(_date, _end, _weekdays, _interval) == 0) {
            throw const TrainingApiException(
              'Selecciona días que coincidan con el periodo de repetición.',
            );
          }
          body.addAll({
            'start': date,
            'end': _end.toIso8601String().substring(0, 10),
            'weekdays': _weekdays.toList()..sort(),
            'intervalWeeks': _interval,
          });
        } else {
          if (_mode == 1 && _dates.isEmpty) {
            throw const TrainingApiException('Selecciona al menos una fecha');
          }
          body['dates'] = _mode == 1 ? (_dates.toList()..sort()) : [date];
        }
        final template = _activeTemplate;
        if (template != null) {
          body.remove('title');
          body.remove('exercises');
          body['version'] = template['version'];
        }
        final payload = jsonEncode([template?['id'], body]);
        if (_lastPayload != payload) {
          _requestKey = newRequestKey();
          _lastPayload = payload;
        }
        body['requestKey'] = _requestKey;
        if (template == null) {
          await _repository.schedule(body);
        } else {
          await _repository.scheduleTemplate(template['id'] as String, body);
        }
      }
      if (mounted) {
        setState(() {
          _dirty = false;
          _saving = false;
        });
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _integer(String? value, int max) {
    final n = int.tryParse(value ?? '');
    return n == null || n < 1 || n > max ? 'Entre 1 y $max' : null;
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_dirty && !_saving,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _requestBack();
    },
    child: Scaffold(
      bottomNavigationBar: IgnorePointer(
        ignoring: _saving,
        child: CustomNavBar(
          currentIndex: 1,
          isTopLevel: false,
          beforeNavigate: _confirmLeave,
        ),
      ),
      appBar: AppBar(
        title: Text(
          _templateEditor
              ? 'Editar plantilla'
              : _editing
              ? 'Editar sesión'
              : 'Nueva planificación',
        ),
        leading: const BackButton(),
      ),
      body: Form(
        key: _form,
        onChanged: _markDirty,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_canSelectTemplate)
              TextButton.icon(
                onPressed: _saving ? null : _selectTemplate,
                icon: const Icon(Icons.bookmarks_outlined),
                label: const Text('Usar plantilla'),
              ),
            if (_canSelectTemplate)
              TextButton.icon(
                onPressed: _saving ? null : _generateDraft,
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Generar rutina con IA'),
              ),
            if (_activeTemplate != null)
              TextButton(
                onPressed: _saving
                    ? null
                    : () => setState(() => _activeTemplate = null),
                child: const Text('Personalizar esta copia'),
              ),
            TextFormField(
              controller: _title,
              readOnly: _activeTemplate != null,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Nombre de la rutina',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Introduce un nombre' : null,
            ),
            if (_canSelectTemplate)
              DropdownButtonFormField<int>(
                key: ValueKey(_mode),
                initialValue: _mode,
                decoration: const InputDecoration(labelText: 'Programación'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Un día')),
                  DropdownMenuItem(value: 1, child: Text('Varias fechas')),
                  DropdownMenuItem(value: 2, child: Text('Repetir por semana')),
                ],
                onChanged: _saving
                    ? null
                    : (v) => setState(() {
                        _mode = v ?? 0;
                        _dirty = true;
                      }),
              ),
            if (!_templateEditor)
              ListTile(
                title: Text(
                  _mode == 2
                      ? 'Fecha inicial'
                      : _mode == 1
                      ? 'Añadir fecha'
                      : 'Fecha de entrenamiento',
                ),
                subtitle: Text(_date.toIso8601String().substring(0, 10)),
                trailing: const Icon(Icons.calendar_month),
                onTap: _saving
                    ? null
                    : () async {
                        final today = trainingToday();
                        final last = lastTrainingDate(today);
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: clampTrainingDate(_date, today, last),
                          firstDate: today,
                          lastDate: last,
                        );
                        if (selected != null && mounted) {
                          setState(() {
                            _date = selected;
                            _end = clampTrainingDate(_end, _date, last);
                            if (!_templateEditor && _mode == 1) {
                              _dates.add(
                                selected.toIso8601String().substring(0, 10),
                              );
                            }
                            _dirty = true;
                          });
                        }
                      },
              ),
            if (!_templateEditor && _mode == 1)
              Wrap(
                spacing: 8,
                children: (_dates.toList()..sort())
                    .map(
                      (d) => InputChip(
                        label: Text(d),
                        onDeleted: _saving
                            ? null
                            : () => setState(() {
                                _dates.remove(d);
                                _dirty = true;
                              }),
                      ),
                    )
                    .toList(),
              ),
            if (!_templateEditor && _mode == 2) ...[
              ListTile(
                title: const Text('Repetir hasta'),
                subtitle: Text(_end.toIso8601String().substring(0, 10)),
                trailing: const Icon(Icons.event_repeat),
                onTap: _saving
                    ? null
                    : () async {
                        final today = trainingToday();
                        final last = lastTrainingDate(today);
                        final first = clampTrainingDate(_date, today, last);
                        final end = await showDatePicker(
                          context: context,
                          initialDate: clampTrainingDate(_end, first, last),
                          firstDate: first,
                          lastDate: last,
                        );
                        if (end != null && mounted) {
                          setState(() {
                            _end = end;
                            _dirty = true;
                          });
                        }
                      },
              ),
              Wrap(
                spacing: 6,
                children: List.generate(
                  7,
                  (i) => FilterChip(
                    label: Text(
                      const [
                        'Lun',
                        'Mar',
                        'Mié',
                        'Jue',
                        'Vie',
                        'Sáb',
                        'Dom',
                      ][i],
                    ),
                    selected: _weekdays.contains(i + 1),
                    onSelected: _saving
                        ? null
                        : (v) => setState(() {
                            v ? _weekdays.add(i + 1) : _weekdays.remove(i + 1);
                            _dirty = true;
                          }),
                  ),
                ),
              ),
              DropdownButtonFormField<int>(
                initialValue: _interval,
                decoration: const InputDecoration(labelText: 'Repetir cada'),
                items: [1, 2, 3, 4]
                    .map(
                      (n) => DropdownMenuItem(
                        value: n,
                        child: Text('$n semana(s)'),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (v) => setState(() {
                        _interval = v ?? 1;
                        _dirty = true;
                      }),
              ),
              Text(
                'Sesiones previstas: ${recurringSessionCount(_date, _end, _weekdays, _interval)}',
              ),
            ],
            if (_editing && widget.initialQuest!['planId'] != null)
              SwitchListTile(
                title: const Text(
                  'Aplicar a esta sesión y las futuras de la serie',
                ),
                subtitle: const Text(
                  'Reprogramar desplaza las fechas futuras el mismo número de días.',
                ),
                value: _futureSeries,
                onChanged: _saving
                    ? null
                    : (v) => setState(() {
                        _futureSeries = v;
                        _dirty = true;
                      }),
              ),
            if (_hasExecution)
              const Text(
                'Ya hay actividad registrada. Puedes cambiar el nombre o la fecha; los ejercicios se conservan.',
              ),
            for (final t in _targets)
              AbsorbPointer(
                key: ObjectKey(t),
                absorbing: _hasExecution || _saving || _activeTemplate != null,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        if (_targets.length > 1 &&
                            !_hasExecution &&
                            _activeTemplate == null)
                          Align(
                            alignment: Alignment.centerRight,
                            child: IconButton(
                              tooltip: 'Quitar ejercicio',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () {
                                setState(() {
                                  _targets.remove(t);
                                  _dirty = true;
                                });
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => t.dispose(),
                                );
                              },
                            ),
                          ),
                        TextFormField(
                          controller: t.name,
                          maxLength: 120,
                          decoration: const InputDecoration(
                            labelText: 'Ejercicio',
                          ),
                          onChanged: (_) {
                            if (t.catalogId != null) {
                              setState(() => t.catalogId = null);
                            }
                          },
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Introduce un ejercicio'
                              : null,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _hasExecution || _saving
                                ? null
                                : () => _selectExercise(t),
                            icon: const Icon(Icons.search),
                            label: Text(
                              t.catalogId == null
                                  ? 'Buscar en el catálogo'
                                  : 'Cambiar ejercicio del catálogo',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: t.sets,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Series objetivo',
                          ),
                          validator: (v) => _integer(v, 100),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: t.reps,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Repeticiones objetivo',
                          ),
                          validator: (v) => _integer(v, 1000),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: t.weight,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Peso objetivo (kg)',
                          ),
                          validator: (v) {
                            final n = double.tryParse(v ?? '');
                            return n == null || !n.isFinite || n < 0 || n > 2000
                                ? 'Peso entre 0 y 2000 kg'
                                : null;
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            TextButton.icon(
              onPressed:
                  _saving ||
                      _hasExecution ||
                      _activeTemplate != null ||
                      _targets.length >= 50
                  ? null
                  : () => setState(() {
                      _targets.add(_Target());
                      _dirty = true;
                    }),
              icon: const Icon(Icons.add),
              label: const Text('Añadir ejercicio'),
            ),
            if (_canSelectTemplate && _activeTemplate == null)
              OutlinedButton.icon(
                onPressed: _saving ? null : () => _save(asTemplate: true),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Guardar como plantilla'),
              ),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              if (!_templateEditor)
                TextButton(
                  onPressed: _saving ? null : _checkSavedPlan,
                  child: const Text('Consultar planificación guardada'),
                ),
            ],
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? 'Guardando…'
                    : _editing || _templateEditor
                    ? 'Guardar cambios'
                    : _aiDraft
                    ? 'Confirmar y programar'
                    : 'Crear planificación',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
