import 'package:flutter/foundation.dart';

import '../data/training_repository.dart';

class QuestProvider extends ChangeNotifier {
  final TrainingRepository repository;
  QuestProvider(this.repository);
  List<Map<String, dynamic>> quests = [];
  final Set<String> saving = {};
  bool loading = false;
  bool _disposed = false;
  String? error;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void>? _read;

  Future<void> load() {
    if (saving.isNotEmpty) return Future.value();
    return _read ??= _load().whenComplete(() => _read = null);
  }

  Future<void> _load() async {
    loading = true;
    error = null;
    _notify();
    try {
      quests = await repository.list();
    } catch (e) {
      error = '$e';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<Map<String, dynamic>> savedExercise(
    String questId,
    String exerciseId,
  ) async {
    await load();
    if (error case final message?) throw Exception(message);
    for (final quest in quests) {
      if (quest['questId'] != questId) continue;
      for (final exercise
          in (quest['exercises'] as List? ?? [])
              .whereType<Map<String, dynamic>>()) {
        if (exercise['id'] == exerciseId) return exercise;
      }
    }
    throw Exception('El ejercicio ya no figura en la misión.');
  }

  Future<void> record(
    Map<String, dynamic> quest,
    Map<String, dynamic> exercise,
    Map<String, dynamic> values,
  ) async {
    await _read;
    final key = exercise['id'] as String;
    if (!saving.add(key)) return;
    _notify();
    try {
      await repository.record(quest['questId'] as String, key, values);
      // The PUT is authoritative. Update only this exercise; no second GET can hide a successful save.
      exercise['completedSets'] = values['sets'];
      exercise['completedReps'] = values['reps'];
      exercise['completedWeightKg'] = values['weightKg'];
      quest['status'] = 'IN_PROGRESS';
      for (final current in quests.where(
        (current) => current['questId'] == quest['questId'],
      )) {
        for (final item
            in (current['exercises'] as List? ?? [])
                .whereType<Map<String, dynamic>>()) {
          if (item['id'] == key) {
            item['completedSets'] = values['sets'];
            item['completedReps'] = values['reps'];
            item['completedWeightKg'] = values['weightKg'];
            current['status'] = 'IN_PROGRESS';
          }
        }
      }
      error = null;
    } finally {
      saving.remove(key);
      _notify();
    }
  }

  Future<void> complete(Map<String, dynamic> quest) async {
    await _read;
    final id = quest['questId'] as String;
    if (!saving.add(id)) return;
    _notify();
    try {
      await repository.complete(id);
      quest['status'] = 'COMPLETED';
      for (final current in quests.where(
        (current) => current['questId'] == id,
      )) {
        current['status'] = 'COMPLETED';
      }
      error = null;
    } finally {
      saving.remove(id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
