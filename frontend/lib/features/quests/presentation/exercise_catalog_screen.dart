import 'dart:async';

import 'package:flutter/material.dart';

import '../data/training_repository.dart';

class ExerciseCatalogScreen extends StatefulWidget {
  const ExerciseCatalogScreen({super.key, required this.repository});

  final TrainingRepository repository;

  @override
  State<ExerciseCatalogScreen> createState() => _ExerciseCatalogScreenState();
}

class _ExerciseCatalogScreenState extends State<ExerciseCatalogScreen> {
  static const _groups = {
    'CHEST': 'Pecho',
    'BACK': 'Espalda',
    'SHOULDERS': 'Hombros',
    'ARMS': 'Brazos',
    'CORE': 'Abdomen',
    'GLUTES': 'Glúteos',
    'LEGS': 'Piernas',
    'FULL_BODY': 'Cuerpo completo',
  };
  static const _equipment = {
    'BODYWEIGHT': 'Peso corporal',
    'BARBELL': 'Barra',
    'DUMBBELLS': 'Mancuernas',
    'RESISTANCE_BANDS': 'Bandas',
    'PULL_UP_BAR': 'Barra de dominadas',
    'MACHINE': 'Máquina',
    'KETTLEBELL': 'Pesa rusa',
  };
  static const _types = {
    'STRENGTH': 'Fuerza',
    'CARDIO': 'Cardio',
    'MOBILITY': 'Movilidad',
  };

  String _query = '';
  String? _group;
  String? _gear;
  String? _type;
  Timer? _debounce;
  late Future<List<ExerciseCatalogItem>> _results;

  @override
  void initState() {
    super.initState();
    _results = _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<ExerciseCatalogItem>> _search() =>
      widget.repository.searchExercises(
        query: _query.trim(),
        muscleGroup: _group,
        equipment: _gear,
        type: _type,
      );

  void _refresh() {
    _debounce?.cancel();
    final results = _search();
    setState(() {
      _results = results;
    });
  }

  Widget _filter(
    String label,
    String? value,
    Map<String, String> options,
    ValueChanged<String?> change,
  ) => DropdownButtonFormField<String>(
    initialValue: value ?? '',
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      const DropdownMenuItem(value: '', child: Text('Todos')),
      for (final item in options.entries)
        DropdownMenuItem(value: item.key, child: Text(item.value)),
    ],
    onChanged: (value) {
      change(value == '' ? null : value);
      _refresh();
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Catálogo de ejercicios')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar ejercicio',
                    prefixIcon: Icon(Icons.search),
                    counterText: '',
                  ),
                  maxLength: 120,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    _query = value;
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 300),
                      _refresh,
                    );
                  },
                  onSubmitted: (_) => _refresh(),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Filtros'),
                  children: [
                    _filter(
                      'Grupo muscular',
                      _group,
                      _groups,
                      (value) => _group = value,
                    ),
                    _filter(
                      'Equipo',
                      _gear,
                      _equipment,
                      (value) => _gear = value,
                    ),
                    _filter('Tipo', _type, _types, (value) => _type = value),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ExerciseCatalogItem>>(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: _refresh,
                      child: const Text('No se pudo cargar. Reintentar'),
                    ),
                  );
                }
                final exercises = snapshot.data!;
                if (exercises.isEmpty) {
                  return const Center(
                    child: Text('No se encontraron ejercicios'),
                  );
                }
                return ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: exercises.length,
                  itemBuilder: (context, index) {
                    final exercise = exercises[index];
                    final details = [
                      _groups[exercise.muscleGroup],
                      _equipment[exercise.equipment],
                      _types[exercise.type],
                    ].whereType<String>();
                    return ListTile(
                      title: Text(exercise.name),
                      subtitle: Text(
                        exercise.custom ? 'Personalizado' : details.join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, exercise),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
