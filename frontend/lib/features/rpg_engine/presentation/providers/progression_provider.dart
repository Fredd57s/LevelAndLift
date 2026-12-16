import 'package:flutter/foundation.dart';

import '../../data/progression_repository.dart';

class ProgressionProvider extends ChangeNotifier {
  final ProgressionRepository repository;
  ProgressionProvider(this.repository);
  Map<String, dynamic> data = {};
  List<Map<String, dynamic>> quests = [];
  List<Map<String, dynamic>> messages = [];
  bool loading = false;
  bool suggesting = false;
  bool changingPlan = false;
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
      final results = await Future.wait([
        repository.overview(),
        repository.quests(),
        repository.messages(),
      ]);
      data = results[0] as Map<String, dynamic>;
      quests = results[1] as List<Map<String, dynamic>>;
      messages = results[2] as List<Map<String, dynamic>>;
    } catch (e) {
      error = '$e';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<Map<String, dynamic>?> recommend({
    String? questId,
    String? exercise,
  }) async {
    if (suggesting) return null;
    suggesting = true;
    error = null;
    _notify();
    try {
      final result = await repository.recommend(
        questId: questId,
        exercise: exercise,
      );
      data['suggestions'] = [
        result,
        ...(data['suggestions'] as List? ?? []).where(
          (s) => s['id'] != result['id'],
        ),
      ];
      return result;
    } catch (e) {
      error = '$e';
      return null;
    } finally {
      suggesting = false;
      _notify();
    }
  }

  Future<bool> changePlan({
    bool resume = false,
    String? end,
    String reason = 'PERSONAL',
  }) async {
    if (changingPlan) return false;
    changingPlan = true;
    error = null;
    _notify();
    try {
      if (resume) {
        await repository.resume();
      } else {
        await repository.pause(end, reason);
      }
      await load();
      return true;
    } catch (e) {
      error = '$e';
      return false;
    } finally {
      changingPlan = false;
      _notify();
    }
  }

  Future<void> read(Map<String, dynamic> message) async {
    try {
      await repository.read(message['id'] as String);
      message['read'] = true;
    } catch (e) {
      error = '$e';
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
