import 'package:flutter/foundation.dart';

import '../../data/progression_repository.dart';

class ProgressSection<T> {
  T? value;
  String? problem;
  bool loading = false;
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
  String? suggestionError;
  String? planningError;
  String? inboxActionError;
  String? get error => overview.problem ?? planningError ?? suggestionError;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _load<T>(
    ProgressSection<T> section,
    Future<T> Function() fetch,
  ) async {
    if (section.loading) return;
    section.loading = true;
    section.problem = null;
    _notify();
    try {
      section.value = await fetch();
    } catch (failure) {
      section.problem = '$failure';
    } finally {
      section.loading = false;
      _notify();
    }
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

  Future<void> load() async {
    await Future.wait([loadSummary(), loadMessages()]);
  }

  Future<Map<String, dynamic>?> recommend({
    String? questId,
    String? exercise,
  }) async {
    if (suggesting) return null;
    suggesting = true;
    suggestionError = null;
    _notify();
    try {
      final item = await repository.recommend(
        questId: questId,
        exercise: exercise,
      );
      _recentSuggestions.removeWhere((saved) => saved['id'] == item['id']);
      _recentSuggestions.insert(0, item);
      return item;
    } catch (failure) {
      suggestionError = '$failure';
      return null;
    } finally {
      suggesting = false;
      _notify();
    }
  }

  Future<bool> changePlan({
    bool resume = false,
    String? end,
    String? reason,
  }) async {
    if (changingPlan) return false;
    changingPlan = true;
    planningError = null;
    _notify();
    try {
      if (resume) {
        await repository.resume();
      } else {
        await repository.pause(end, reason ?? 'PERSONAL');
      }
      await loadSummary();
      return true;
    } catch (failure) {
      planningError = '$failure';
      return false;
    } finally {
      changingPlan = false;
      _notify();
    }
  }

  Future<void> read(Map<String, dynamic> message) async {
    inboxActionError = null;
    try {
      await repository.read(message['id'] as String);
      inbox.value = messages
          .map(
            (item) =>
                item['id'] == message['id'] ? {...item, 'read': true} : item,
          )
          .toList();
    } catch (failure) {
      inboxActionError = '$failure';
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
