import 'package:flutter/foundation.dart';

import '../../data/progression_repository.dart';

class ProgressSection<T> {
  T? value;
  String? problem;
  bool loading = false;
  Future<void>? pending;
}

class ProgressionProvider extends ChangeNotifier {
  final ProgressionRepository repository;
  ProgressionProvider(this.repository);

  final overview = ProgressSection<Map<String, dynamic>>();
  final routineList = ProgressSection<List<Map<String, dynamic>>>();
  final inbox = ProgressSection<List<Map<String, dynamic>>>();
  Map<String, dynamic> get data => overview.value ?? const {};
  List<Map<String, dynamic>> get quests => routineList.value ?? const [];
  List<Map<String, dynamic>> get messages => inbox.value ?? const [];
  bool get loading => overview.loading || routineList.loading;
  List<Map<String, dynamic>> get suggestions {
    final saved = (data['suggestions'] as List? ?? [])
        .whereType<Map<String, dynamic>>();
    return [
      ..._recentSuggestions,
      ...saved.where(
        (item) =>
            !_recentSuggestions.any((recent) => recent['id'] == item['id']),
      ),
    ];
  }

  final _recentSuggestions = <Map<String, dynamic>>[];
  bool suggesting = false;
  bool changingPlan = false;
  bool _disposed = false;
  int _generation = 0;
  String? suggestionError;
  String? planningError;
  String? inboxActionError;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void invalidate() {
    _generation++;
    suggesting = changingPlan = false;
    for (final section in [overview, routineList, inbox]) {
      section.loading = false;
      section.pending = null;
    }
  }

  void reset() {
    invalidate();
    for (final section in [overview, routineList, inbox]) {
      section.value = null;
      section.problem = null;
    }
    _recentSuggestions.clear();
    suggesting = changingPlan = false;
    suggestionError = planningError = inboxActionError = null;
    _notify();
  }

  Future<void> _load<T>(
    ProgressSection<T> section,
    Future<T> Function() fetch,
  ) {
    if (_disposed) return Future.value();
    if (section.loading) return section.pending ?? Future.value();
    final generation = _generation;
    section.loading = true;
    section.problem = null;
    _notify();
    return section.pending = (() async {
      try {
        final value = await fetch();
        if (!_disposed && generation == _generation) section.value = value;
      } catch (failure) {
        if (!_disposed && generation == _generation) {
          section.problem = '$failure';
        }
      } finally {
        if (!_disposed && generation == _generation) {
          section.loading = false;
          section.pending = null;
          _notify();
        }
      }
    })();
  }

  Future<void> loadSummary() async {
    await Future.wait([loadOverview(), loadQuests()]);
  }

  Future<void> loadOverview() => _load(overview, repository.overview);
  Future<void> loadQuests() => _load(routineList, repository.quests);
  Future<void> loadMessages() {
    inboxActionError = null;
    return _load(inbox, repository.messages);
  }

  Future<Map<String, dynamic>?> recommend({
    String? questId,
    String? exercise,
  }) async {
    if (suggesting) return null;
    final generation = _generation;
    suggesting = true;
    suggestionError = null;
    _notify();
    try {
      final item = await repository.recommend(
        questId: questId,
        exercise: exercise,
      );
      if (_disposed || generation != _generation) return null;
      _recentSuggestions.removeWhere((saved) => saved['id'] == item['id']);
      _recentSuggestions.insert(0, item);
      return item;
    } catch (failure) {
      if (generation == _generation) suggestionError = '$failure';
      return null;
    } finally {
      if (generation == _generation) suggesting = false;
      _notify();
    }
  }

  Future<bool> changePlan({
    bool resume = false,
    String? end,
    String? reason,
  }) async {
    if (changingPlan) return false;
    final generation = _generation;
    changingPlan = true;
    planningError = null;
    _notify();
    try {
      if (resume) {
        await repository.resume();
      } else {
        await repository.pause(end, reason ?? 'PERSONAL');
      }
      if (_disposed || generation != _generation) return false;
      await loadSummary();
      return !_disposed && generation == _generation;
    } catch (failure) {
      if (generation == _generation) planningError = '$failure';
      return false;
    } finally {
      if (generation == _generation) changingPlan = false;
      _notify();
    }
  }

  Future<void> read(Map<String, dynamic> message) async {
    final generation = _generation;
    inboxActionError = null;
    try {
      await repository.read(message['id'] as String);
      if (_disposed || generation != _generation) return;
      inbox.value = messages
          .map(
            (item) =>
                item['id'] == message['id'] ? {...item, 'read': true} : item,
          )
          .toList();
    } catch (failure) {
      if (generation == _generation) inboxActionError = '$failure';
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
