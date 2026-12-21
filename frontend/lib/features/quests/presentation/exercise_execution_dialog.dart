import 'package:flutter/material.dart';

class ExerciseExecutionDialog extends StatefulWidget {
  final Map<String, dynamic> exercise;
  final Future<void> Function(Map<String, dynamic>) save;
  final Future<Map<String, dynamic>> Function()? readSaved;
  const ExerciseExecutionDialog({
    super.key,
    required this.exercise,
    required this.save,
    this.readSaved,
  });
  @override
  State<ExerciseExecutionDialog> createState() =>
      _ExerciseExecutionDialogState();
}

class _ExerciseExecutionDialogState extends State<ExerciseExecutionDialog> {
  final _form = GlobalKey<FormState>();
  late final _sets = TextEditingController(
    text: '${widget.exercise['completedSets'] ?? 0}',
  );
  late final _reps = TextEditingController(
    text: '${widget.exercise['completedReps'] ?? 0}',
  );
  late final _weight = TextEditingController(
    text: '${widget.exercise['completedWeightKg'] ?? 0}',
  );
  bool _saving = false;
  bool _checking = false;
  String? _savedMessage;
  String? _error;
  @override
  void dispose() {
    _sets.dispose();
    _reps.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
      _savedMessage = null;
    });
    try {
      await widget.save({
        'sets': int.parse(_sets.text),
        'reps': int.parse(_reps.text),
        'weightKg': double.parse(_weight.text.replaceAll(',', '.')),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _checkSaved() async {
    setState(() {
      _checking = true;
      _savedMessage = null;
    });
    try {
      final saved = await widget.readSaved!();
      if (mounted) {
        setState(
          () => _savedMessage =
              'Guardado: ${saved['completedSets']} × ${saved['completedReps']} · ${saved['completedWeightKg']} kg',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _savedMessage =
              'No se pudo consultar el registro. Intenta nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text('${widget.exercise['name']}'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Objetivo: ${widget.exercise['targetSets']} × ${widget.exercise['targetReps']} · ${widget.exercise['targetWeightKg']} kg',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _sets,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Series realizadas',
                ),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 0 || n > 100 ? 'Entre 0 y 100' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reps,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Repeticiones'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null || n < 0 || n > 1000
                      ? 'Entre 0 y 1000'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _weight,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Peso (kg)'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return n == null || !n.isFinite || n < 0 || n > 2000
                      ? 'Entre 0 y 2000 kg'
                      : null;
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              if (_savedMessage != null) Text(_savedMessage!),
            ],
          ),
        ),
      ),
      actions: [
        if (_error != null && widget.readSaved != null)
          TextButton(
            onPressed: _checking || _saving ? null : _checkSaved,
            child: Text(_checking ? 'Consultando…' : 'Consultar guardado'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving || _checking ? null : _save,
          child: Text(_saving ? 'Guardando…' : 'Guardar'),
        ),
      ],
    ),
  );
}
