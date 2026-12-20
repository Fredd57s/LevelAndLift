import 'package:flutter/material.dart';

import '../../../core/network/training_api.dart';
import '../../athlete_profile/domain/sports_profile.dart';
import '../data/training_repository.dart';

class RoutineDraftScreen extends StatefulWidget {
  const RoutineDraftScreen({
    super.key,
    required this.repository,
    this.onSessionExpired,
  });

  final TrainingRepository repository;
  final VoidCallback? onSessionExpired;

  @override
  State<RoutineDraftScreen> createState() => _RoutineDraftScreenState();
}

class _RoutineDraftScreenState extends State<RoutineDraftScreen> {
  static const _days = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
  final _weekdays = <int>{};
  final _equipment = <String>{};
  String? _goal;
  bool _loading = false;
  String? _error;

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final draft = await widget.repository.routineDraft({
        'goal': ?_goal,
        if (_weekdays.isNotEmpty) 'weekdays': _weekdays.toList()..sort(),
        if (_equipment.isNotEmpty) 'equipment': _equipment.toList(),
      });
      if (mounted) Navigator.pop(context, draft);
    } catch (error) {
      if (!mounted) return;
      if (error is TrainingApiException &&
          error.sessionExpired &&
          widget.onSessionExpired != null) {
        widget.onSessionExpired!();
        Navigator.pop(context);
      } else {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Generar rutina con IA')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Elige tus preferencias para este borrador. Si dejas un campo vacío, '
            'se usará el dato que autorizaste en tu perfil o una opción general.',
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _goal ?? '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Objetivo'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Según mi perfil')),
              for (final item in profileGoals.entries)
                DropdownMenuItem(value: item.key, child: Text(item.value)),
            ],
            onChanged: _loading
                ? null
                : (value) => setState(() => _goal = value == '' ? null : value),
          ),
          const SizedBox(height: 16),
          Text(
            'Días disponibles',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (var index = 0; index < _days.length; index++)
                FilterChip(
                  label: Text(_days[index]),
                  selected: _weekdays.contains(index + 1),
                  onSelected: _loading
                      ? null
                      : (selected) => setState(() {
                          if (selected) {
                            _weekdays.add(index + 1);
                          } else {
                            _weekdays.remove(index + 1);
                          }
                        }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Equipo disponible',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final item in profileEquipment.entries)
                FilterChip(
                  label: Text(item.value),
                  selected: _equipment.contains(item.key),
                  onSelected: _loading
                      ? null
                      : (selected) => setState(() {
                          if (selected) {
                            _equipment.add(item.key);
                          } else {
                            _equipment.remove(item.key);
                          }
                        }),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _generate,
            child: Text(
              _loading
                  ? 'Generando…'
                  : _error == null
                  ? 'Generar borrador'
                  : 'Reintentar',
            ),
          ),
        ],
      ),
    ),
  );
}
