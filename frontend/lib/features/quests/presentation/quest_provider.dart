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

  Future<void> load() async {
    if (loading) return;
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

  Future<void> record(
    Map<String, dynamic> quest,
    Map<String, dynamic> exercise,
    Map<String, dynamic> values,
  ) async {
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
      error = null;
    } finally {
      saving.remove(key);
      _notify();
    }
  }

  Future<void> complete(Map<String, dynamic> quest) async {
    final id = quest['questId'] as String;
    if (!saving.add(id)) return;
    _notify();
    try {
      await repository.complete(id);
      quest['status'] = 'COMPLETED';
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
