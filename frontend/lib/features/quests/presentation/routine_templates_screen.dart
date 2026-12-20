import 'package:flutter/material.dart';

import '../data/training_repository.dart';

class RoutineTemplatesScreen extends StatefulWidget {
  const RoutineTemplatesScreen({
    super.key,
    required this.repository,
    required this.edit,
  });

  final TrainingRepository repository;
  final Future<bool?> Function(BuildContext, Map<String, dynamic>) edit;

  @override
  State<RoutineTemplatesScreen> createState() => _RoutineTemplatesScreenState();
}

class _RoutineTemplatesScreenState extends State<RoutineTemplatesScreen> {
  late Future<List<Map<String, dynamic>>> _templates = widget.repository
      .templates();

  void _reload() {
    final request = widget.repository.templates();
    setState(() {
      _templates = request;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Plantillas de rutinas')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _templates,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _reload,
              child: const Text('No se pudieron cargar. Reintentar'),
            ),
          );
        }
        final templates = snapshot.data!;
        if (templates.isEmpty) {
          return const Center(
            child: Text('Aún no tienes plantillas guardadas.'),
          );
        }
        return ListView.builder(
          itemCount: templates.length,
          itemBuilder: (context, index) {
            final template = templates[index];
            final count = (template['exercises'] as List).length;
            return ListTile(
              title: Text(template['title'] as String),
              subtitle: Text(count == 1 ? '1 ejercicio' : '$count ejercicios'),
              onTap: () => Navigator.pop(context, template),
              trailing: IconButton(
                tooltip: 'Editar plantilla',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final saved = await widget.edit(context, template);
                  if (mounted && saved == true) _reload();
                },
              ),
            );
          },
        );
      },
    ),
  );
}
